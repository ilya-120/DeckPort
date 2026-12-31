using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace DeckPort
{
    internal sealed partial class MainWindow
    {
        private static readonly string[] URLs = { "", "https://music.yandex.ru/", "https://music.apple.com/", "https://soundcloud.com/" };
        private readonly WebView2[] views = new WebView2[4];
        private readonly string level = File.ReadAllText(Path.Combine(UiPath, "level.js"));
        private readonly string transport = File.ReadAllText(Path.Combine(UiPath, "transport.js"));
        private readonly Slot[] slots = {new Slot(), new Slot()};
        private CoreWebView2 Active => views[mode]?.CoreWebView2;

        private sealed class Info
        {
            public string title {get;set;}
            public string artist {get;set;}
            public bool playing {get;set;}
            public double duration {get;set;}
            public double position {get;set;}
            public bool supported {get;set;}
            public double @base {get;set;} = -1;
        }
        private sealed class Slot
        {
            public int Service;
            public bool Busy;
            public double Base = -1, Sent = -1;
            public Info Info = new Info();
        }
        private static bool Finite(double d) => !double.IsInfinity(d) && !double.IsNaN(d);
        private static string Host(string address) =>
            Uri.TryCreate(address,UriKind.Absolute,out var uri) && uri.Scheme=="https" && uri.IsDefaultPort
            ? uri.IdnHost.ToLowerInvariant() : "";
        internal static bool IsPlayer(int service,string address)
        {
            string host=Host(address);
            return service switch {
                1 => host=="music.yandex.ru" || host=="music.yandex.com",
                2 => host=="music.apple.com",
                3 => host=="soundcloud.com" || host=="www.soundcloud.com",
                _ => false
            };
        }
        internal static bool Allowed(int service,string address)
        {
            if (address=="about:blank") return true;
            string host=Host(address);
            bool Domain(string suffix) => host==suffix || host.EndsWith("."+suffix,StringComparison.Ordinal);
            return service switch {
                1 => Domain("yandex.ru") || Domain("yandex.com") || Domain("ya.ru"),
                2 => Domain("apple.com") || Domain("icloud.com"),
                3 => Domain("soundcloud.com") || Domain("accounts.google.com") || Domain("apple.com"),
                _ => false
            };
        }
        private void ConfigureService(int service, CoreWebView2 core)
        {
            // Service content never receives the local UI's file/MIDI bridge.
            core.Settings.IsWebMessageEnabled=false;
            core.Settings.AreHostObjectsAllowed=false;
            core.NavigationStarting += (_, a) =>
            {
                if (Allowed(service,a.Uri)) return;
                a.Cancel=true;
                Toast("Ссылка вне сайта сервиса. Используйте кнопку «В браузере».");
            };
            core.DownloadStarting += (_, a) => a.Cancel=true;
            core.NewWindowRequested += async (_, a) =>
            {
                a.Handled=true;
                if (closing || !a.IsUserInitiated || !Allowed(service,a.Uri)) return;
                using (var pending=a.GetDeferral())
                {
                    var popup=new Form { Text="Вход", Width=580, Height=690, StartPosition=FormStartPosition.CenterParent };
                    try
                    {
                        var child=new WebView2 { Dock=DockStyle.Fill, AllowExternalDrop=false };
                        popup.Controls.Add(child);
                        popup.Show(this);
                        await child.EnsureCoreWebView2Async(environment);
                        if (closing || popup.IsDisposed) return;
                        var page=child.CoreWebView2;
                        ConfigureService(service,page);
                        page.SourceChanged += (sender,ev) => popup.Text=Host(page.Source);
                        page.WindowCloseRequested += (sender,ev) => popup.Close();
                        a.NewWindow=page;
                    }
                    catch { popup.Dispose(); Toast("Попробуйте войти в обычном браузере."); }
                }
            };
        }
        private async void Switch(int target,bool route)
        {
            if (target<0 || target>3 || mode==target || smoke) return;
            if (mode!=0 && views[mode]!=null)
            {
                if (!slots.Any(s=>s.Service==mode)) Pause(mode);
                views[mode].Visible=false;
            }
            mode=target;
            UpdateState();
            if (target==0) return;
            if (route) OpenExternal("ms-settings:sound");
            var view=views[target];
            if (view==null)
            {
                view=views[target]=new WebView2 { Visible=false, AllowExternalDrop=false, BackColor=BackColor };
                Controls.Add(view);
                LayoutPlayers();
                try
                {
                    await view.EnsureCoreWebView2Async(environment);
                    if (closing) return;
                    var core=view.CoreWebView2;
                    ConfigureService(target,core);
                    core.SourceChanged += (_, e) =>
                    {
                        if (!e.IsNewDocument) return;
                        for (int k=0;k<2;k++)
                            if (slots[k].Service==target) slots[k]=new Slot { Service=target };
                    };
                    core.Navigate(URLs[target]);
                }
                catch
                {
                    if (closing) return;
                    views[target]=null;
                    view.Dispose();
                    if (mode==target) mode=0;
                    Toast("Не удалось открыть плеер. Обновите Microsoft Edge WebView2 Runtime.");
                    return;
                }
            }
            if (!closing && mode==target && view.CoreWebView2!=null)
            {
                if (!slots.Any(s=>s.Service==target)) view.CoreWebView2.IsMuted=false;
                view.Show();
                view.BringToFront();
            }
        }
        private void Bind(int k)
        {
            if (mode==0 || !IsPlayer(mode,Active?.Source)) { Toast("Вернитесь в плеер после входа."); return; }
            if (slots[k].Service==mode) { Release(k); return; }
            if (slots[k].Service!=0) { Toast("Сначала снимите предыдущий плеер."); return; }
            if (slots[1-k].Service==mode) { Toast("Для второй деки выберите другой сервис."); return; }
            if (mixer.Decks[k].Playing || mixer.Decks[k].Loading) { Toast("Поставьте локальную деку на паузу."); return; }
            slots[k]=new Slot { Service=mode };
            UpdateState();
        }
        private void Release(int k)
        {
            var slot=slots[k];
            if (slot.Service==0) return;
            slots[k]=new Slot();
            Pause(slot.Service,slot.Base);
        }
        private async void Pause(int service,double restore=-1)
        {
            var core=views[service]?.CoreWebView2;
            if (core==null) return;
            try
            {
                if (service!=mode && !slots.Any(s=>s.Service==service)) core.IsMuted=true;
                if (!IsPlayer(service,core.Source)) return;
                string reset=restore>=0 ? "("+level+")(1,"+json.Serialize(restore)+");" : "";
                await core.ExecuteScriptAsync("(()=>{const kit=location.hostname==='music.apple.com'&&window.MusicKit?.getInstance?.();"+
                    "if(kit?.isPlaying)kit.pause();document.querySelectorAll('audio,video').forEach(m=>m.pause());"+reset+"})()");
            }
            catch { Toast("Проверьте паузу на сайте сервиса."); }
        }
        private async void Transport(int service,int direction)
        {
            if (service<1 || service>3 || direction<-1 || direction>1) return;
            var core=views[service]?.CoreWebView2;
            if (!IsPlayer(service,core?.Source)) return;
            try
            {
                if (await core.ExecuteScriptAsync("("+transport+")("+direction+")")=="true") return;
            }
            catch { }
            Toast("Выберите трек и запустите его на сайте сервиса.");
        }
        private async void Sync(Slot slot,double gain)
        {
            if (slot.Busy || (Math.Abs(slot.Sent-gain)<0.0001 && ticks%9!=0)) return;
            var core=views[slot.Service]?.CoreWebView2;
            if (!IsPlayer(slot.Service,core?.Source)) { slot.Info=new Info(); return; }
            slot.Busy=true;
            slot.Sent=gain;
            try
            {
                // A zero fader additionally mutes this view, even on unsupported site players.
                bool mute=gain<=0;
                if (core.IsMuted!=mute) core.IsMuted=mute;
                var result=await core.ExecuteScriptAsync("("+level+")("+json.Serialize(gain)+","+json.Serialize(slot.Base)+")");
                if (closing || result.Length>8192) return;
                var info=json.Deserialize<Info>(result) ?? new Info();
                if (slot.Base<0 && info.@base>=0 && info.@base<=1) slot.Base=info.@base;
                slot.Info=info;
            }
            catch { slot.Info=new Info(); }
            finally { slot.Busy=false; }
        }
    }
}
