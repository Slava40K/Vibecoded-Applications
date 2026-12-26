using System.Collections.Generic;
using UnityEngine;

namespace Frontline64.Game
{
    /// <summary>Leuchtspuren, Explosionen und selbst erzeugte Klänge (keine fremden Dateien).</summary>
    public static class Effects
    {
        static AudioClip shot, click, boom;
        static readonly List<AudioSource> pool = new List<AudioSource>();
        static int next;

        public static AudioClip Shot => shot != null ? shot : shot = Noise("Schuss", 0.16f, 28f, 0.55f);
        public static AudioClip Click => click != null ? click : click = Noise("Klick", 0.04f, 90f, 0.9f);
        public static AudioClip Boom => boom != null ? boom : boom = Noise("Explosion", 0.9f, 5f, 0.08f);

        static AudioClip Noise(string name, float seconds, float decay, float brightness)
        {
            const int rate = 22050;
            var samples = new float[(int)(rate * seconds)];
            var random = new System.Random(name.Length);
            float last = 0f, peak = 0.001f;
            for (int i = 0; i < samples.Length; i++)
            {
                float white = (float)(random.NextDouble() * 2 - 1);
                last = Mathf.Lerp(last, white, brightness);
                samples[i] = last * Mathf.Exp(-decay * i / rate);
                peak = Mathf.Max(peak, Mathf.Abs(samples[i]));
            }
            for (int i = 0; i < samples.Length; i++) samples[i] *= 0.8f / peak;
            var clip = AudioClip.Create(name, samples.Length, 1, rate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        /// <summary>Feste Zahl an Tonquellen, damit 64 Schützen nicht tausende Objekte erzeugen.</summary>
        public static void PlayAt(AudioClip clip, Vector3 position, float volume)
        {
            var camera = Camera.main;
            if (camera != null && (camera.transform.position - position).sqrMagnitude > 150f * 150f) return;
            pool.RemoveAll(s => s == null);
            while (pool.Count < 32)
            {
                var source = new GameObject("Klang").AddComponent<AudioSource>();
                source.spatialBlend = 1f;
                source.minDistance = 5f;
                source.maxDistance = 150f;
                source.rolloffMode = AudioRolloffMode.Linear;
                pool.Add(source);
            }
            var free = pool[next = (next + 1) % pool.Count];
            free.transform.position = position;
            free.clip = clip;
            free.volume = volume;
            free.Play();
        }

        public static void Tracer(Vector3 from, Vector3 to)
        {
            var delta = to - from;
            float length = delta.magnitude;
            if (length < 2f) return;
            var tracer = Build.Box("Spur", null, Vector3.zero, new Vector3(0.025f, 0.025f, length - 1f),
                new Color(1f, 0.85f, 0.35f), false);
            tracer.transform.position = from + delta * 0.5f;
            tracer.transform.rotation = Quaternion.LookRotation(delta);
            Object.Destroy(tracer, 0.04f);
        }

        public static void Blast(Vector3 center, float radius)
        {
            var colors = new[] { new Color(1f, 0.6f, 0.15f), new Color(1f, 0.85f, 0.3f), new Color(0.25f, 0.23f, 0.22f) };
            for (int i = 0; i < 9; i++)
            {
                var offset = Random.insideUnitSphere * radius * 0.4f;
                var piece = Build.Box("Blitz", null, center + offset, Vector3.one * Random.Range(0.3f, 0.35f + radius * 0.25f), colors[i % 3], false);
                piece.transform.rotation = Random.rotation;
                Object.Destroy(piece, Random.Range(0.08f, 0.3f));
            }
            PlayAt(Boom, center, 1f);
        }
    }
}
