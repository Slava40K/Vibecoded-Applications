using UnityEngine;

namespace Frontkante.Game
{
    /// <summary>Leuchtspuren und selbst erzeugte Klänge (keine fremden Dateien).</summary>
    public static class Effects
    {
        static AudioClip shot, click;

        public static AudioClip Shot => shot != null ? shot : shot = Noise("Schuss", 0.16f, 28f, 0.55f);
        public static AudioClip Click => click != null ? click : click = Noise("Klick", 0.04f, 90f, 0.9f);

        static AudioClip Noise(string name, float seconds, float decay, float brightness)
        {
            const int rate = 22050;
            var samples = new float[(int)(rate * seconds)];
            var random = new System.Random(name.Length);
            float last = 0f;
            for (int i = 0; i < samples.Length; i++)
            {
                float white = (float)(random.NextDouble() * 2 - 1);
                last = Mathf.Lerp(last, white, brightness);
                samples[i] = last * Mathf.Exp(-decay * i / rate);
            }
            var clip = AudioClip.Create(name, samples.Length, 1, rate, false);
            clip.SetData(samples, 0);
            return clip;
        }

        public static void PlayAt(AudioClip clip, Vector3 position, float volume)
        {
            var sound = new GameObject("Klang");
            sound.transform.position = position;
            var source = sound.AddComponent<AudioSource>();
            source.clip = clip;
            source.volume = volume;
            source.spatialBlend = 1f;
            source.minDistance = 4f;
            source.maxDistance = 120f;
            source.rolloffMode = AudioRolloffMode.Linear;
            source.Play();
            Object.Destroy(sound, clip.length + 0.1f);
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
    }
}
