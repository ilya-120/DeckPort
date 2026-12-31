using System;
using System.IO;
using System.Threading.Tasks;
using NAudio.Wave;

namespace DeckPort
{
    internal static class Checks
    {
        public static void Log(string text)
        {
            string path=Environment.GetEnvironmentVariable("DECKPORT_TEST_LOG");
            if (!string.IsNullOrEmpty(path)) File.AppendAllText(path, text+Environment.NewLine);
        }
        public static void Require(bool ok, string description)
        {
            if (!ok) throw new InvalidOperationException(description);
        }
        public static void Run()
        {
            Require(MainWindow.Allowed(2,"https://account.apple.com/"),"Apple sign in");
            Require(!MainWindow.Allowed(2,"https://music.apple.com.example.org/"),"Domain boundary");
            Require(!MainWindow.IsPlayer(2,"https://account.apple.com/"),"No player scripts on sign in");
            Require(!MainWindow.Allowed(1,"http://music.yandex.ru/"),"HTTPS only");
            Require(!MainWindow.Allowed(3,"https://deckport.invalid/"),"Isolation");
            string path=Path.Combine(Path.GetTempPath(),Guid.NewGuid()+".wav");
            try
            {
                using (var writer=new WaveFileWriter(path,new WaveFormat(44100,16,2)))
                    writer.Write(new byte[176400],0,176400);
                var decoded=Track.Decode(path);
                Require(decoded.Frames==44100 && decoded.Wave.Length==620,"WAV decoder");
            }
            finally { File.Delete(path); }

            var mixer=new Mixer();
            Deck a=mixer.Decks[0], b=mixer.Decks[1];
            a.Track=new Track(new short[]{16384,-8192,16384,-8192,0,0},44100);
            b.Track=new Track(new short[]{-8192,16384,-8192,16384,0,0},44100);
            a.Playing=b.Playing=b.Phones=true;
            mixer.Cross=0;
            byte[] data=new byte[16];
            bool Sample(int i,double value) => Math.Abs(BitConverter.ToSingle(data,i*4)-value)<.0001;
            mixer.Read(data,0,16);
            Require(Sample(0,.24) && Sample(1,-.12) && Sample(2,-.12) && Sample(3,.24),"Master and pre-fader headphones");
            mixer.Cross=1;
            b.Phones=false;
            mixer.Read(data,0,16);
            Require(Sample(0,-.12) && Sample(1,.24) && Sample(2,0) && Sample(3,0),"Crossfader");
            mixer.Stop();
            mixer.Configure(48000,2);
            mixer.Tone(1);
            mixer.Read(data,0,16);
            Require(Sample(0,0) && Sample(1,0) && Sample(2,0) && Sample(3,0),"No CUE leak on stereo");
            Log("Audio, URL restrictions and local decoding passed.");
        }
    }

    internal sealed partial class MainWindow
    {
        public bool Passed { get; private set; }
        public void TestFailure(Exception error)
        {
            Checks.Log(error.ToString());
            Close();
        }
        private async Task WaitFor(Func<bool> condition,string description)
        {
            for (int i=0;i<80;i++)
            {
                if (condition()) return;
                await Task.Delay(100);
            }
            throw new TimeoutException(description);
        }
        private async Task SmokePlayers()
        {
            for (int k=0;k<2;k++)
            {
                Switch(k+1,false);
                await WaitFor(()=>Active?.DocumentTitle=="Fixture","Opening offline player "+k);
                Midi(0x96 | ((0x46+k)<<8) | (127<<16));
                await WaitFor(()=>slots[k].Info.supported,"Setting player volume "+k);
            }
            var first=views[1];
            var second=views[2];
            Switch(0,false);
            Checks.Require(!first.Visible && !second.Visible,"Both players are hidden");
            Midi(0xb6 | 31<<8);
            Midi(0xb6 | 63<<8);
            await WaitFor(()=>!first.CoreWebView2.IsMuted && second.CoreWebView2.IsMuted,"Fade left");
            Midi(0xb6 | 31<<8 | 127<<16);
            Midi(0xb6 | 63<<8 | 127<<16);
            await WaitFor(()=>first.CoreWebView2.IsMuted && !second.CoreWebView2.IsMuted,"Fade right");
            Switch(1,false);
            Checks.Require(first==views[1] && first.Visible && second==views[2],"Retained players");
            Release(0);
            Release(1);
            await WaitFor(()=>!first.CoreWebView2.IsMuted,"Restore active player");
            Checks.Log("Two offline WebView2 players, MIDI LOAD, hidden faders and release passed.");
        }
        private async void SmokeUI()
        {
            try
            {
                Midi(0xb6 | 31<<8 | 127<<16);
                Midi(0xb6 | 63<<8 | 127<<16);
                Midi(0xb0 | 19<<8 | 64<<16);
                Checks.Require(mixer.Cross==1 && Math.Abs(mixer.Decks[0].Volume-.5)<.001, "MIDI faders");
                var track=new Track(new short[88200],44100);
                mixer.Decks[0].Track=track;
                Send("loaded",new {deck=0,title="DeckPort test", wave=track.Wave});
                UpdateState();
                await Task.Delay(600);
                var core=shell.CoreWebView2;
                string result=await core.ExecuteScriptAsync("document.querySelectorAll('.deck').length===2 && "+
                    "document.querySelector('#d0 .name').textContent==='DeckPort test' && "+
                    "document.querySelector('#cross').value==='1' && document.querySelector('#testCue').disabled");
                Checks.Require(result=="true","WebView2 shell state: "+result);
                await core.ExecuteScriptAsync("document.querySelector('#cross').value='0.25';document.querySelector('#cross').oninput()");
                await Task.Delay(500);
                Checks.Require(Math.Abs(mixer.Cross-.25)<.001,"WebView2 message to native mixer");
                Checks.Log("Local WebView2, controller simulation and UI bridge passed.");
                await SmokePlayers();
                Passed=true;
                Close();
            }
            catch (Exception ex) { TestFailure(ex); }
        }
    }
}
