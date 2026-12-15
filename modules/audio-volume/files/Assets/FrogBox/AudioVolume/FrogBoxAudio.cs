// FrogBox Unity Pack - optional module "audio-volume" (pack-managed).
// Centralized volume controls per channel, persisted in PlayerPrefs ("FrogBox.Audio.*").
//   Master  -> AudioListener.volume (always).
//   Others  -> either tag AudioSources with FrogBoxAudioSource, or bind an AudioMixer with BindMixer().
// No mixer asset or scene setup is required. Missing clips/sources are ignored, never fatal.
using System;
using UnityEngine;
using UnityEngine.Audio;

namespace FrogBox.AudioVolume
{
    public enum FrogBoxAudioChannel
    {
        Master = 0,
        Music = 1,
        Sfx = 2,
        Ui = 3,
        Voice = 4,
        Ambience = 5
    }

    public static class FrogBoxAudio
    {
        const string KeyPrefix = "FrogBox.Audio.";
        static readonly int ChannelCount = Enum.GetValues(typeof(FrogBoxAudioChannel)).Length;

        static float[] s_volumes;
        static bool s_muted;
        static AudioMixer s_mixer;
        static string s_mixerParameterFormat = "{0}Volume";

        /// <summary>Raised with the channel whose volume changed (Master also fires on mute changes).</summary>
        public static event Action<FrogBoxAudioChannel> VolumeChanged;

        public static float GetVolume(FrogBoxAudioChannel channel)
        {
            EnsureLoaded();
            int i = (int)channel;
            return i >= 0 && i < s_volumes.Length ? s_volumes[i] : 1f;
        }

        /// <summary>Linear 0..1 volume. Saved immediately unless save is false (e.g. while dragging a slider).</summary>
        public static void SetVolume(FrogBoxAudioChannel channel, float volume, bool save = true)
        {
            EnsureLoaded();
            int i = (int)channel;
            if (i < 0 || i >= s_volumes.Length) return;
            s_volumes[i] = Mathf.Clamp01(volume);
            if (save) Save();
            Apply(channel);
        }

        public static bool Muted
        {
            get { EnsureLoaded(); return s_muted; }
            set { EnsureLoaded(); s_muted = value; Save(); Apply(FrogBoxAudioChannel.Master); }
        }

        /// <summary>Optional: drive exposed AudioMixer parameters (default names "MusicVolume", "SfxVolume", ...).
        /// Master stays on AudioListener.volume. Channels without a matching exposed parameter are skipped.</summary>
        public static void BindMixer(AudioMixer mixer, string parameterFormat = "{0}Volume")
        {
            s_mixer = mixer;
            s_mixerParameterFormat = string.IsNullOrEmpty(parameterFormat) ? "{0}Volume" : parameterFormat;
            for (int i = 1; i < ChannelCount; i++) Apply((FrogBoxAudioChannel)i);
        }

        public static bool IsMixerBound(FrogBoxAudioChannel channel)
        {
            if (s_mixer == null || channel == FrogBoxAudioChannel.Master) return false;
            float ignored;
            return s_mixer.GetFloat(string.Format(s_mixerParameterFormat, channel), out ignored);
        }

        public static float LinearToDecibels(float linear)
        {
            return linear <= 0.0001f ? -80f : Mathf.Log10(linear) * 20f;
        }

        /// <summary>Null-safe one-shot on a channel. A missing clip or source is ignored.</summary>
        public static void PlayOneShot(AudioSource source, AudioClip clip, FrogBoxAudioChannel channel, float volumeScale = 1f)
        {
            if (source == null || clip == null) return;
            source.PlayOneShot(clip, volumeScale * GetSourceScale(channel));
        }

        /// <summary>Factor to apply on an AudioSource for a channel: 1 for Master (already on AudioListener)
        /// and for mixer-bound channels, otherwise the channel volume.</summary>
        public static float GetSourceScale(FrogBoxAudioChannel channel)
        {
            if (channel == FrogBoxAudioChannel.Master || IsMixerBound(channel)) return 1f;
            return GetVolume(channel);
        }

        public static void Save()
        {
            EnsureLoaded();
            for (int i = 0; i < s_volumes.Length; i++)
            {
                PlayerPrefs.SetFloat(KeyPrefix + (FrogBoxAudioChannel)i, s_volumes[i]);
            }
            PlayerPrefs.SetInt(KeyPrefix + "Muted", s_muted ? 1 : 0);
            PlayerPrefs.Save();
        }

        public static void ResetToDefaults()
        {
            EnsureLoaded();
            for (int i = 0; i < s_volumes.Length; i++) s_volumes[i] = 1f;
            s_muted = false;
            Save();
            for (int i = 0; i < ChannelCount; i++) Apply((FrogBoxAudioChannel)i);
        }

        static void EnsureLoaded()
        {
            if (s_volumes != null) return;
            s_volumes = new float[ChannelCount];
            for (int i = 0; i < ChannelCount; i++)
            {
                s_volumes[i] = Mathf.Clamp01(PlayerPrefs.GetFloat(KeyPrefix + (FrogBoxAudioChannel)i, 1f));
            }
            s_muted = PlayerPrefs.GetInt(KeyPrefix + "Muted", 0) == 1;
        }

        static void Apply(FrogBoxAudioChannel channel)
        {
            EnsureLoaded();
            if (channel == FrogBoxAudioChannel.Master)
            {
                AudioListener.volume = s_muted ? 0f : s_volumes[0];
            }
            else if (s_mixer != null)
            {
                s_mixer.SetFloat(string.Format(s_mixerParameterFormat, channel), LinearToDecibels(s_volumes[(int)channel]));
            }

            Action<FrogBoxAudioChannel> handler = VolumeChanged;
            if (handler == null) return;
            try { handler(channel); }
            catch (Exception e) { Debug.LogException(e); }
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            VolumeChanged = null;
            s_volumes = null;
            s_mixer = null;
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void ApplySaved()
        {
            try
            {
                EnsureLoaded();
                Apply(FrogBoxAudioChannel.Master);
            }
            catch (Exception e)
            {
                Debug.LogWarning("[FrogBox] Could not apply saved audio volumes: " + e.Message);
            }
        }
    }
}
