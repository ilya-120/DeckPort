using System;
using System.Runtime.InteropServices;
using NAudio.CoreAudioApi;
using NAudio.Midi;
using NAudio.Wave;

namespace DeckPort
{
    internal sealed class Hardware : IDisposable
    {
        private readonly Mixer mixer;
        private readonly Action<int> received;
        private WasapiOut output;
        private string deviceId;
        private MidiIn input;
        private MidiLights lights;
        private int inId = -1, outId = -1;
        public bool Audio => output != null && output.PlaybackState == PlaybackState.Playing;
        public bool Cue => Audio && mixer.WaveFormat.Channels == 4;
        public bool Midi => input != null;
        public bool DefaultDDJ { get; private set; }
        public int Error { get; private set; }

        public Hardware(Mixer mixer, Action<int> received)
        {
            this.mixer = mixer;
            this.received = received;
        }
        private static bool DDJ(string name) =>
            name?.IndexOf("DDJ-400", StringComparison.OrdinalIgnoreCase) >= 0;

        public void Refresh()
        {
            try { RefreshAudio(); }
            catch (Exception e) { Error = e.HResult; CloseAudio(); }
            try { RefreshMidi(); }
            catch { CloseMidi(); }
        }
        private void RefreshAudio()
        {
            DefaultDDJ = false;
            using (var devices = new MMDeviceEnumerator())
            {
                try
                {
                    using (var current = devices.GetDefaultAudioEndpoint(DataFlow.Render, Role.Multimedia))
                        DefaultDDJ = DDJ(current.FriendlyName);
                }
                catch (COMException) { /* No default endpoint. */ }

                string found = null;
                foreach (var endpoint in devices.EnumerateAudioEndPoints(DataFlow.Render, DeviceState.Active))
                {
                    using (endpoint)
                    {
                        if (DDJ(endpoint.FriendlyName) &&
                            endpoint.FriendlyName.IndexOf("PHONES", StringComparison.OrdinalIgnoreCase) < 0)
                            found = endpoint.ID;
                    }
                    if (found != null) break;
                }
                if (found == deviceId && Audio) return;
                CloseAudio();
                Error = 0;
                if (found == null) return;
                using (var device = devices.GetDevice(found))
                {
                    int channels, rate;
                    using (var client = device.AudioClient)
                    {
                        channels = client.MixFormat.Channels;
                        rate = client.MixFormat.SampleRate;
                    }
                    if (channels < 2) throw new NotSupportedException();
                    // Shared WASAPI keeps browser playback possible. Never downmix CUE to stereo.
                    mixer.Configure(rate, channels == 4 ? 4 : 2);
                    output = new WasapiOut(device, AudioClientShareMode.Shared, true, 40);
                    output.Init(mixer);
                    output.Play();
                    deviceId = found;
                }
            }
        }

        private void CloseAudio()
        {
            if (output == null) return;
            mixer.Stop();
            var old = output;
            output = null;
            deviceId = null;
            try { old.Dispose(); } catch (COMException) { }
        }
        private void RefreshMidi()
        {
            int src=-1, dst=-1;
            for (int i=0; i<MidiIn.NumberOfDevices; ++i)
                if (DDJ(MidiIn.DeviceInfo(i).ProductName)) { src=i; break; }
            for (int i=0; i<MidiOut.NumberOfDevices; ++i)
                if (DDJ(MidiOut.DeviceInfo(i).ProductName)) { dst=i; break; }
            if (src==inId && dst==outId) return;
            CloseMidi();
            if (src<0) return;
            input = new MidiIn(src);
            input.MessageReceived += OnMessage;
            input.Start();
            inId=src;
            if (dst>=0) lights = new MidiLights(dst);
            outId=dst;
        }
        private void OnMessage(object sender, MidiInMessageEventArgs args) => received(args.RawMessage);
        public void Led(int channel, int note, int value) => lights?.Send(channel, note, value);
        private void CloseMidi()
        {
            var old = input;
            input = null;
            inId = outId = -1;
            lights?.Dispose();
            lights = null;
            if (old == null) return;
            old.MessageReceived -= OnMessage;
            try { old.Stop(); } catch { }
            old.Dispose();
        }
        public void Dispose() { CloseMidi(); CloseAudio(); }
    }

    // WinMM requires the SysEx buffer and MIDIHDR to stay alive until playback completes.
    internal sealed class MidiLights : IDisposable
    {
        [DllImport("winmm.dll")] private static extern int midiOutOpen(out IntPtr h, int id, IntPtr callback, IntPtr user, int flags);
        [DllImport("winmm.dll")] private static extern int midiOutShortMsg(IntPtr h, int message);
        [DllImport("winmm.dll")] private static extern int midiOutPrepareHeader(IntPtr h, IntPtr hdr, int size);
        [DllImport("winmm.dll")] private static extern int midiOutLongMsg(IntPtr h, IntPtr hdr, int size);
        [DllImport("winmm.dll")] private static extern int midiOutUnprepareHeader(IntPtr h, IntPtr hdr, int size);
        [DllImport("winmm.dll")] private static extern int midiOutReset(IntPtr h);
        [DllImport("winmm.dll")] private static extern int midiOutClose(IntPtr h);

        [StructLayout(LayoutKind.Sequential, Pack=1)]
        private struct Header
        {
            public IntPtr Data;
            public uint Length, Recorded;
            public IntPtr User;
            public uint Flags;
            public IntPtr Next, Reserved;
            public uint Offset;
            [MarshalAs(UnmanagedType.ByValArray, SizeConst=8)] public IntPtr[] Extra;
        }
        private IntPtr handle, header, data;
        private readonly int size = Marshal.SizeOf(typeof(Header));
        private readonly int[] last = new int[16*128*2];
        private bool prepared;
        public MidiLights(int index)
        {
            if (midiOutOpen(out handle, index, IntPtr.Zero, IntPtr.Zero, 0) != 0)
            { handle=IntPtr.Zero; return; }
            // Current control positions, same DDJ-400 status request as Sources/MIDI.h.
            byte[] query = {0xf0,0x00,0x40,0x05,0,0,2,6,0,3,1,0xf7};
            data = Marshal.AllocHGlobal(query.Length);
            Marshal.Copy(query,0,data,query.Length);
            header = Marshal.AllocHGlobal(size);
            Marshal.StructureToPtr(new Header { Data=data, Length=(uint)query.Length, Extra=new IntPtr[8] }, header, false);
            prepared = midiOutPrepareHeader(handle,header,size)==0;
            if (prepared) midiOutLongMsg(handle,header,size);
        }
        public void Send(int status, int note, int value)
        {
            if (handle==IntPtr.Zero) return;
            int slot = (status>=0xB0 ? 2048 : 0) + (status&15)*128 + note;
            if (last[slot] == value+1) return;
            if (midiOutShortMsg(handle, status | (note<<8) | (value<<16))==0) last[slot]=value+1;
        }
        public void Dispose()
        {
            if (handle==IntPtr.Zero) return;
            for (int k=0; k<2; ++k)
            {
                Send(0x90+k,11,0); Send(0x90+k,12,0); Send(0x90+k,84,0); Send(0xb0+k,2,0);
            }
            midiOutReset(handle);
            if (!prepared || midiOutUnprepareHeader(handle,header,size)==0)
            {
                Marshal.FreeHGlobal(header);
                Marshal.FreeHGlobal(data);
            }
            midiOutClose(handle);
            handle=IntPtr.Zero;
        }
    }
}
