using System;
using System.IO;
using System.Threading;
using NAudio.Wave;
using NAudio.Wave.SampleProviders;

namespace DeckPort
{
    internal sealed class Track
    {
        public readonly short[] Samples;
        public readonly int Rate, Frames;
        public readonly int[] Wave = new int[620];

        public Track(short[] samples, int rate)
        {
            Samples = samples;
            Rate = rate;
            Frames = samples.Length / 2;
            if (Frames < 2) throw new InvalidDataException();
            for (int i = 0; i < Frames; ++i)
            {
                int bin = (int)((long)i * Wave.Length / Frames);
                int peak = Math.Max(Math.Abs((int)samples[2*i]), Math.Abs((int)samples[2*i+1]));
                Wave[bin] = Math.Max(Wave[bin], peak * 100 / 32768);
            }
        }

        public static Track Decode(string path)
        {
            if (!File.Exists(path)) throw new FileNotFoundException();
            using (WaveStream input = Path.GetExtension(path).Equals(".wav", StringComparison.OrdinalIgnoreCase)
                ? (WaveStream)new WaveFileReader(path) : new MediaFoundationReader(path))
            {
                ISampleProvider reader = input.ToSampleProvider();
                if (reader.WaveFormat.Channels == 1) reader = new MonoToStereoSampleProvider(reader);
                int rate = reader.WaveFormat.SampleRate;
                if (reader.WaveFormat.Channels != 2 || rate < 8000 || rate > 192000)
                    throw new InvalidDataException();
                // Store signed stereo PCM. Bound memory even for malformed duration metadata.
                int limit = Math.Min(1800 * rate * 2, 192000000);
                int used = 0;
                var pcm = new short[Math.Min(limit, 60 * rate)];
                var block = new float[8192];
                int n;
                while ((n = reader.Read(block, 0, block.Length)) > 0)
                {
                    if (used + n > limit) throw new InvalidDataException();
                    if (used + n > pcm.Length) Array.Resize(ref pcm, Math.Min(limit, pcm.Length*2));
                    for (int i = 0; i < n; ++i)
                        pcm[used++] = (short)(Mixer.Clamp(block[i], -1, 1) * 32767);
                }
                Array.Resize(ref pcm, used);
                return new Track(pcm, rate);
            }
        }
    }

    internal sealed class Deck
    {
        public Track Track;
        public double Position, Cue, Peak;
        public double Speed = 1, Trim = 1, Volume = 1, Low = 1, Mid = 1, High = 1;
        public readonly double[] Bass = new double[2], Slow = new double[2];
        public bool Playing, Phones, Loading;
        public int Rate => Track?.Rate ?? 44100;
        public int Frames => Track?.Frames ?? 0;
        public void Seek(double frame)
        {
            Position = Mixer.Clamp(frame, 0, Math.Max(0, Frames - 2));
            Bass[0] = Bass[1] = Slow[0] = Slow[1] = Peak = 0;
        }
    }

    internal sealed class Mixer : IWaveProvider
    {
        public readonly Deck[] Decks = {new Deck(), new Deck()};
        public double Cross = 0.5;
        public WaveFormat WaveFormat { get; private set; }
        private int toneLeft, tonePair;
        private float[] output;

        public Mixer() => Configure(44100, 4);
        public void Configure(int rate, int channels)
        {
            if (channels != 2 && channels != 4) throw new ArgumentOutOfRangeException();
            WaveFormat = WaveFormat.CreateIeeeFloatWaveFormat(rate, channels);
            output = new float[rate * channels];
            if (channels == 2) Decks[0].Phones = Decks[1].Phones = false;
        }
        public static double Clamp(double x, double lo, double hi) => Math.Max(lo, Math.Min(x, hi));
        public double Gain(int k) => Decks[k].Volume * Math.Min(1, 2 * (k == 0 ? 1-Cross : Cross));
        public void Stop()
        {
            lock (this) { Decks[0].Playing = Decks[1].Playing = false; toneLeft = 0; }
        }
        public void Tone(int k)
        {
            if (k*2 >= WaveFormat.Channels) return;
            tonePair = 2*k;
            toneLeft = WaveFormat.SampleRate/2;
        }
        public int Read(byte[] buffer, int offset, int count)
        {
            // The render thread never waits for the UI, the disk or a web player.
            if (count > output.Length * 4 || !Monitor.TryEnter(this))
            {
                Array.Clear(buffer, offset, count);
                return count;
            }
            try
            {
                int channels = WaveFormat.Channels, rate = WaveFormat.SampleRate;
                int frames = count / (4*channels);
                Array.Clear(output, 0, count/4);
                for (int i=0; toneLeft>0 && i<frames; ++i, --toneLeft)
                {
                    int t = rate/2 - toneLeft;
                    double fade = Math.Min(1, Math.Min(t, toneLeft)/1200.0);
                    int at = i*channels + tonePair;
                    output[at] = output[at+1] = (float)(0.0158*fade*Math.Sin(2*Math.PI*440*t/rate));
                }
                for (int k = 0; k < 2; ++k)
                {
                    Deck d = Decks[k];
                    if (!d.Playing || d.Track == null) continue;
                    short[] pcm = d.Track.Samples;
                    double gain = Gain(k), step = d.Speed * d.Rate / rate;
                    for (int i = 0; i < frames; ++i)
                    {
                        int p = (int)d.Position;
                        if (p >= d.Frames-1) { d.Playing=false; d.Seek(0); break; }
                        double fraction = d.Position-p;
                        for (int c = 0; c < 2; ++c)
                        {
                            int index = p*2+c;
                            double x = (pcm[index] + (pcm[index+2]-pcm[index])*fraction)/32768.0;
                            d.Bass[c] += 0.035*(x-d.Bass[c]);
                            d.Slow[c] += 0.35*(x-d.Slow[c]);
                            double y = (d.Bass[c]*d.Low + (d.Slow[c]-d.Bass[c])*d.Mid +
                                       (x-d.Slow[c])*d.High)*d.Trim*0.48;
                            d.Peak = Math.Max(d.Peak, Math.Abs(2*y));
                            output[i*channels+c] += (float)(y*gain);
                            if (d.Phones && channels==4) output[i*channels+2+c] += (float)y;
                        }
                        d.Position += step;
                    }
                }
                for (int i=0; i<count/4; ++i) output[i] = (float)Clamp(output[i], -1, 1);
                Buffer.BlockCopy(output, 0, buffer, offset, count);
                return count;
            }
            finally { Monitor.Exit(this); }
        }
    }
}
