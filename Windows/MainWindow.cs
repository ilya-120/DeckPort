using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace DeckPort
{
    internal sealed partial class MainWindow : Form
    {
        private const string Home = "https://deckport.invalid/index.html";
        private static readonly string UiPath = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "UI");
        private readonly JavaScriptSerializer json = new JavaScriptSerializer();
        private readonly Mixer mixer = new Mixer();
        private readonly Hardware hw;
        private readonly WebView2 shell = new WebView2 { Dock = DockStyle.Fill };
        private readonly List<string> files = new List<string>();
        private readonly Timer timer = new Timer { Interval = 40 };
        private readonly int[,] msb = new int[7,32];
        private CoreWebView2Environment environment;
        private int selected = -1, events, ticks, mode;
        private bool ready, closing;
        private readonly bool smoke;

        public MainWindow(bool smoke)
        {
            this.smoke = smoke;
            hw = new Hardware(mixer, raw =>
            {
                if (!IsHandleCreated || closing) return;
                try { BeginInvoke((Action)(() => { if (!closing) Midi(raw); })); }
                catch (InvalidOperationException) { }
            });
            Text = "DeckPort";
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            BackColor = Color.FromArgb(14,16,20);
            StartPosition = FormStartPosition.CenterScreen;
            Size screen = Screen.PrimaryScreen.WorkingArea.Size;
            ClientSize = new Size(Math.Min(screen.Width-24, 1260), Math.Min(screen.Height-64, 790));
            MinimumSize = new Size(Math.Min(screen.Width, 900), Math.Min(screen.Height, 600));
            Controls.Add(shell);
            Resize += (_, __) => LayoutPlayers();
            timer.Tick += (_, __) => UpdateState();
            Shown += Start;
            FormClosing += (_, __) =>
            {
                closing = true;
                timer.Stop();
                hw.Dispose();
            };
        }

        private async void Start(object sender, EventArgs e)
        {
            try
            {
                string profile = smoke ? Path.Combine(Path.GetTempPath(), "DeckPort-Test-"+Guid.NewGuid())
                    : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "DeckPort", "WebView2");
                environment = await CoreWebView2Environment.CreateAsync(null, profile);
                if (closing) return;
                await shell.EnsureCoreWebView2Async(environment);
                if (closing) return;
                var core = shell.CoreWebView2;
                core.Settings.AreHostObjectsAllowed = false;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.IsZoomControlEnabled = false;
                core.Settings.AreBrowserAcceleratorKeysEnabled = false;
                core.SetVirtualHostNameToFolderMapping("deckport.invalid", UiPath, CoreWebView2HostResourceAccessKind.Deny);
                core.NavigationStarting += (_, a) => a.Cancel = a.Uri != Home;
                core.NewWindowRequested += (_, a) => a.Handled = true;
                core.WebMessageReceived += Message;
                shell.AllowExternalDrop = false;
                LayoutPlayers();
                core.Navigate(Home);
                if (!smoke) hw.Refresh();
                timer.Start();
            }
            catch (Exception ex)
            {
                if (closing) return;
                if (smoke) { TestFailure(ex); return; }
                if (MessageBox.Show("Не удалось запустить WebView2. Проверить установку Microsoft Edge WebView2 Runtime?\n" +
                    ex.Message, Text, MessageBoxButtons.YesNo, MessageBoxIcon.Warning) == DialogResult.Yes)
                    OpenExternal("https://developer.microsoft.com/microsoft-edge/webview2/");
                Close();
            }
        }

        private void LayoutPlayers()
        {
            if (shell.CoreWebView2 == null || ClientSize.Width == 0) return;
            // Keep the 116 CSS pixel header aligned with the native child windows on high-DPI screens.
            double dpi = DeviceDpi / 96.0;
            double fit = Math.Min(1, Math.Min(ClientSize.Width / (960*dpi), ClientSize.Height / (610*dpi)));
            shell.ZoomFactor = Math.Max(0.25, fit);
            int header = (int)Math.Round(116*dpi*shell.ZoomFactor);
            foreach (var w in views)
                if (w != null) w.Bounds = new Rectangle(0, header, ClientSize.Width, Math.Max(1,ClientSize.Height-header));
        }
        private void OpenExternal(string address)
        {
            try { Process.Start(new ProcessStartInfo(address) { UseShellExecute = true }); }
            catch { Toast("Откройте настройки или сайт вручную."); }
        }
        private void Send(string name, object data)
        {
            if (ready && !closing)
                shell.CoreWebView2.PostWebMessageAsJson(json.Serialize(new { @event=name, data }));
        }
        private void Toast(string message) => Send("toast",message);

        private sealed class Command
        {
            public string action { get; set; }
            public int deck { get; set; }
            public double value { get; set; }
            public bool route { get; set; }
        }
        private void Message(object sender, CoreWebView2WebMessageReceivedEventArgs args)
        {
            if (closing || args.Source != Home || shell.CoreWebView2.Source != Home) return;
            var cmd = json.Deserialize<Command>(args.WebMessageAsJson);
            if (cmd==null || cmd.deck<0 || cmd.deck>2 || !Finite(cmd.value)) return;
            // Leave the WebView event before opening a modal file picker or message box.
            BeginInvoke((Action)(() =>
            {
                if (closing) return;
                try { Dispatch(cmd); }
                catch (Exception ex) { if (smoke) TestFailure(ex); else Toast("Не удалось выполнить действие. Повторите попытку."); }
            }));
        }
        private void Dispatch(Command cmd)
        {
            int k=cmd.deck, value=(int)cmd.value;
            switch (cmd.action)
            {
                case "ready":
                    ready = true;
                    UpdateState();
                    if (files.Count > 0) SendTracks();
                    if (smoke) SmokeUI();
                    break;
                case "pick": Pick(k); break;
                case "select": if (value>=0 && value<files.Count) selected=value; break;
                case "mode": Switch(value,cmd.route); break;
                case "bind": if (k<2) Bind(k); break;
                case "unbind": if (k<2) Release(k); break;
                case "route": OpenExternal("ms-settings:sound"); break;
                case "back": if (Active?.CanGoBack==true) Active.GoBack(); break;
                case "reload": Active?.Reload(); break;
                case "transport": Transport(mode,value); break;
                case "browser":
                    if (mode>0) { Pause(mode); OpenExternal(URLs[mode]); }
                    break;
                case "help":
                    MessageBox.Show(this, "Выберите DDJ-400 в настройках звука Windows. Запустите трек на сайте и нажмите LOAD A или LOAD B. Для второй деки выберите другой сервис. Фейдеры зависят от плеера. Открытый отдельно браузер с пульта не управляется.", "Веб-плееры");
                    break;
                case "check":
                    if (!hw.Audio || (k==1 && !hw.Cue) || k>1) return;
                    lock (mixer)
                    {
                        if (mixer.Decks.Any(d=>d.Playing) || slots.Any(s=>s.Service!=0))
                            Toast("Остановите обе деки и снимите веб-плееры.");
                        else mixer.Tone(k);
                    }
                    break;
                default: if (k<2) ControlDeck(cmd.action,k,cmd.value); break;
            }
        }

        private void SendTracks() => Send("tracks",files.Select(f=>Path.GetFileName(f)).ToArray());
        private bool picking;
        private void Pick(int k)
        {
            if (mode!=0 || picking || smoke) return;
            using (var dlg = new OpenFileDialog {
                Filter="Музыка|*.wav;*.mp3;*.m4a;*.aac;*.flac;*.wma", Multiselect=k==2,
                Title="Выберите музыку", CheckFileExists=true, RestoreDirectory=true })
            {
                picking=true;
                try { if (dlg.ShowDialog(this)!=DialogResult.OK) return; }
                finally { picking=false; }
                foreach (string file in dlg.FileNames)
                    if (!files.Contains(file,StringComparer.OrdinalIgnoreCase)) files.Add(file);
                selected = files.FindIndex(f=>string.Equals(f,dlg.FileNames[0],StringComparison.OrdinalIgnoreCase));
                SendTracks();
                if (k<2) LoadFile(k);
            }
        }
        private async void LoadFile(int k)
        {
            Deck d=mixer.Decks[k];
            if (mode!=0 || slots[k].Service!=0 || d.Loading) return;
            if (selected<0 || selected>=files.Count) { Pick(k); return; }
            if (d.Playing) { Toast("Перед заменой трека поставьте деку на паузу."); return; }
            string path=files[selected];
            d.Loading=true;
            try
            {
                Track track = await Task.Run(()=>Track.Decode(path));
                if (closing) return;
                lock (mixer)
                {
                    d.Playing=false; d.Track=track; d.Cue=0; d.Seek(0);
                }
                Send("loaded", new { deck=k, title=Path.GetFileNameWithoutExtension(path), wave=track.Wave });
            }
            catch { Toast("Не удалось прочитать файл. Выберите локальную запись без защиты до 30 минут."); }
            finally { d.Loading=false; }
        }
        private void ControlDeck(string action, int k, double v=0)
        {
            var slot=slots[k];
            if (slot.Service!=0 && action!="volume" && action!="cross")
            {
                if (action=="play") Transport(slot.Service,0);
                if (action=="cue") Pause(slot.Service);
                return;
            }
            Deck d=mixer.Decks[k];
            if (action=="load") { LoadFile(k); return; }
            if (action=="play")
            {
                if (d.Loading) return;
                if (d.Track==null) { LoadFile(k); return; }
                if (!hw.Audio) { Toast("Подключите DDJ-400 и проверьте аудиовыход WASAPI."); return; }
            }
            lock (mixer)
            {
                switch (action)
                {
                    case "play": d.Playing=!d.Playing; break;
                    case "cue": d.Playing=false; d.Seek(d.Cue); break;
                    case "mark": d.Cue=d.Position; break;
                    case "phones": if (hw.Cue) d.Phones=!d.Phones; break;
                    case "seek": d.Seek(d.Frames*v); break;
                    case "jog": d.Seek(d.Position+d.Rate*v); break;
                    case "speed": d.Speed=Mixer.Clamp(v,.9,1.1); break;
                    case "volume": d.Volume=Mixer.Clamp(v,0,1); break;
                    case "cross": mixer.Cross=Mixer.Clamp(v,0,1); break;
                    case "trim": d.Trim=Mixer.Clamp(v,0,2); break;
                    case "low": d.Low=Mixer.Clamp(v,0,2); break;
                    case "mid": d.Mid=Mixer.Clamp(v,0,2); break;
                    case "high": d.High=Mixer.Clamp(v,0,2); break;
                }
            }
        }
        private void Midi(int raw)
        {
            int s=raw&255, k=s&15, a=(raw>>8)&127, b=(raw>>16)&127;
            if ((s&0xf0)!=0xb0 && ((s&0xf0)!=0x90 || b==0)) return;
            ++events;
            if (s==0x96 && (a==0x46 || a==0x47))
            {
                int side=a-0x46;
                if (mode==0) LoadFile(side);
                else if (slots[side].Service!=mode) Bind(side);
                return;
            }
            if (s==0xb6 && a==0x40 && files.Count>0)
                selected=(selected+(b>63?-1:1)+files.Count)%files.Count;
            if (s==0x90 || s==0x91)
            {
                if (a==11 && mode>0 && slots.All(slot=>slot.Service==0) && mixer.Decks[k].Track==null)
                { Transport(mode,0); return; }
                string action = a switch { 11=>"play", 12=>"cue", 72=>"mark", 84=>"phones", _=>null };
                if (action!=null) ControlDeck(action,k);
            }
            if (s!=0xb0 && s!=0xb1 && s!=0xb6) return;
            if (k<2 && (a==0x21 || a==0x22 || a==0x23 || a==0x29))
            { ControlDeck("jog",k,(b-64)*(a==0x29?.10:.007)); return; }
            if (a>=64) return;
            int key=a&31;
            if (a<32) msb[k,key]=b;
            double v=(msb[k,key]*128+(a<32?0:b))/16383.0;
            if (k==6) { if (key==31) ControlDeck("cross",0,v); return; }
            string control = key switch { 0=>"speed", 4=>"trim", 7=>"high", 11=>"mid", 15=>"low", 19=>"volume", _=>null };
            if (control!=null) ControlDeck(control,k,key==0?1+.16*(.5-v):key==19?v:2*v);
        }

        private void UpdateState()
        {
            if (closing || !ready) return;
            if (++ticks%50==0 && !smoke) hw.Refresh();
            object[] decks=new object[2];
            for (int k=0;k<2;++k)
            {
                Deck d=mixer.Decks[k];
                Slot slot=slots[k];
                int service=slot.Service;
                double gain=mixer.Gain(k);
                if (service!=0) Sync(slot,gain);
                bool playing;
                int peak;
                lock (mixer)
                {
                    playing=service==0?d.Playing:slot.Info.playing;
                    peak=service==0?Math.Min(127,(int)(d.Peak*120)):0;
                    d.Peak*=.66;
                    decks[k]=new { pos=d.Position/d.Rate, duration=(double)d.Frames/d.Rate, playing, service,
                        stream=slot.Info, gain, phones=d.Phones, volume=d.Volume, speed=d.Speed, trim=d.Trim,
                        low=d.Low, mid=d.Mid, high=d.High, peak, busy=d.Loading, cue=d.Cue/d.Rate };
                }
                hw.Led(0x90+k,11,playing?127:0);
                hw.Led(0x90+k,12,service==0 && d.Track!=null?127:0);
                hw.Led(0x90+k,84,service==0 && d.Phones?127:0);
                hw.Led(0xb0+k,2,peak);
            }
            var current=Active;
            Send("state",new { audio=hw.Audio, error=hw.Error, midi=hw.Midi, events, cross=mixer.Cross,
                decks, selected, mode, routed=hw.DefaultDDJ, canGoBack=current?.CanGoBack??false,
                restore=false, host=Host(current?.Source), waiting=current==null,
                sampleRate=mixer.WaveFormat.SampleRate, cueAvailable=hw.Cue });
        }
    }
}
