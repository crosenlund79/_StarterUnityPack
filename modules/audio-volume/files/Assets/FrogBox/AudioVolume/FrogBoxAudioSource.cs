// FrogBox Unity Pack - optional module "audio-volume" (pack-managed).
// Add next to an AudioSource to scale it by a FrogBox channel volume (not needed for mixer-bound channels).
using UnityEngine;

namespace FrogBox.AudioVolume
{
    [RequireComponent(typeof(AudioSource))]
    [AddComponentMenu("FrogBox/Audio Channel Source")]
    public sealed class FrogBoxAudioSource : MonoBehaviour
    {
        [SerializeField] FrogBoxAudioChannel channel = FrogBoxAudioChannel.Sfx;
        [SerializeField, Range(0f, 1f)] float baseVolume = 1f;

        AudioSource _source;

        public FrogBoxAudioChannel Channel
        {
            get { return channel; }
            set { channel = value; Refresh(); }
        }

        /// <summary>The source's own volume before the channel volume is applied.</summary>
        public float BaseVolume
        {
            get { return baseVolume; }
            set { baseVolume = Mathf.Clamp01(value); Refresh(); }
        }

        void Reset()
        {
            AudioSource source = GetComponent<AudioSource>();
            if (source != null) baseVolume = source.volume;
        }

        void OnEnable()
        {
            _source = GetComponent<AudioSource>();
            FrogBoxAudio.VolumeChanged += OnVolumeChanged;
            Refresh();
        }

        void OnDisable()
        {
            FrogBoxAudio.VolumeChanged -= OnVolumeChanged;
        }

        void OnVolumeChanged(FrogBoxAudioChannel changed)
        {
            if (changed == channel) Refresh();
        }

        void Refresh()
        {
            if (_source == null) return;
            _source.volume = baseVolume * FrogBoxAudio.GetSourceScale(channel);
        }
    }
}
