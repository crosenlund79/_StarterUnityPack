// FrogBox Unity Pack - optional module "graphics-presets" (pack-managed).
// Pipeline-agnostic graphics presets built on the project's own Quality levels (Project Settings > Quality).
// Built-in, URP and HDRP all map their own settings/assets per Quality level, so no pipeline API is used.
// Choices persist in PlayerPrefs ("FrogBox.Graphics.*") and are re-applied before the first scene loads.
using System;
using UnityEngine;

namespace FrogBox.GraphicsPresets
{
    public static class FrogBoxGraphics
    {
        const string KeyPreset = "FrogBox.Graphics.Preset";
        const string KeyVSync = "FrogBox.Graphics.VSync";
        const string KeyTargetFps = "FrogBox.Graphics.TargetFps";
        const string KeyWidth = "FrogBox.Graphics.Width";
        const string KeyHeight = "FrogBox.Graphics.Height";
        const string KeyFullScreenMode = "FrogBox.Graphics.FullScreenMode";

        static int s_startupPreset = -1;

        /// <summary>Raised after any setting is applied.</summary>
        public static event Action Changed;

        /// <summary>Preset names = the project's Quality level names, lowest first.</summary>
        public static string[] PresetNames { get { return QualitySettings.names; } }

        public static int CurrentPreset { get { return QualitySettings.GetQualityLevel(); } }

        public static string CurrentPresetName
        {
            get
            {
                string[] names = QualitySettings.names;
                int i = QualitySettings.GetQualityLevel();
                return i >= 0 && i < names.Length ? names[i] : string.Empty;
            }
        }

        public static bool SetPreset(int index, bool save = true)
        {
            string[] names = QualitySettings.names;
            if (names.Length == 0 || index < 0 || index >= names.Length)
            {
                Debug.LogWarning("[FrogBox] Graphics preset index out of range: " + index);
                return false;
            }
            QualitySettings.SetQualityLevel(index, true);
            ApplyOverrides(); // a Quality level can carry its own vSync setting
            if (save)
            {
                PlayerPrefs.SetString(KeyPreset, names[index]);
                PlayerPrefs.Save();
            }
            RaiseChanged();
            return true;
        }

        public static bool SetPreset(string name, bool save = true)
        {
            int index = Array.IndexOf(QualitySettings.names, name);
            if (index < 0)
            {
                Debug.LogWarning("[FrogBox] Unknown graphics preset: " + name);
                return false;
            }
            return SetPreset(index, save);
        }

        public static void NextPreset() { SetPreset(Mathf.Min(CurrentPreset + 1, QualitySettings.names.Length - 1)); }

        public static void PreviousPreset() { SetPreset(Mathf.Max(CurrentPreset - 1, 0)); }

        /// <summary>Rough hardware-based suggestion (index into PresetNames). Never applied automatically.</summary>
        public static int SuggestPreset()
        {
            int count = QualitySettings.names.Length;
            if (count <= 1) return 0;
            int vram = SystemInfo.graphicsMemorySize; // MB
            float tier = vram >= 6000 ? 1f : vram >= 3000 ? 0.66f : vram >= 1500 ? 0.33f : 0f;
            if (SystemInfo.processorCount <= 2) tier = Mathf.Min(tier, 0.33f);
            return Mathf.Clamp(Mathf.RoundToInt(tier * (count - 1)), 0, count - 1);
        }

        public static bool VSync
        {
            get { return QualitySettings.vSyncCount > 0; }
            set
            {
                PlayerPrefs.SetInt(KeyVSync, value ? 1 : 0);
                PlayerPrefs.Save();
                ApplyOverrides();
                RaiseChanged();
            }
        }

        /// <summary>-1 = platform default. Ignored by Unity while VSync is on (desktop).</summary>
        public static int TargetFrameRate
        {
            get { return Application.targetFrameRate; }
            set
            {
                PlayerPrefs.SetInt(KeyTargetFps, value);
                PlayerPrefs.Save();
                ApplyOverrides();
                RaiseChanged();
            }
        }

        /// <summary>Resolution and window mode (standalone platforms).</summary>
        public static void SetDisplay(int width, int height, FullScreenMode mode, bool save = true)
        {
            if (width <= 0 || height <= 0) return;
            Screen.SetResolution(width, height, mode);
            if (save)
            {
                PlayerPrefs.SetInt(KeyWidth, width);
                PlayerPrefs.SetInt(KeyHeight, height);
                PlayerPrefs.SetInt(KeyFullScreenMode, (int)mode);
                PlayerPrefs.Save();
            }
            RaiseChanged();
        }

        /// <summary>Forget saved choices and return to the project's default Quality level.</summary>
        public static void ResetToDefaults()
        {
            foreach (string key in new[] { KeyPreset, KeyVSync, KeyTargetFps, KeyWidth, KeyHeight, KeyFullScreenMode })
            {
                PlayerPrefs.DeleteKey(key);
            }
            PlayerPrefs.Save();
            if (s_startupPreset >= 0) QualitySettings.SetQualityLevel(s_startupPreset, true);
            Application.targetFrameRate = -1;
            RaiseChanged();
        }

        static void ApplyOverrides()
        {
            if (PlayerPrefs.HasKey(KeyVSync)) QualitySettings.vSyncCount = PlayerPrefs.GetInt(KeyVSync) > 0 ? 1 : 0;
            if (PlayerPrefs.HasKey(KeyTargetFps)) Application.targetFrameRate = PlayerPrefs.GetInt(KeyTargetFps);
        }

        static void RaiseChanged()
        {
            Action handler = Changed;
            if (handler == null) return;
            try { handler(); }
            catch (Exception e) { Debug.LogException(e); }
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            Changed = null; // supports "Enter Play Mode Options" without domain reload
            s_startupPreset = -1;
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.BeforeSceneLoad)]
        static void ApplySaved()
        {
            try
            {
                s_startupPreset = QualitySettings.GetQualityLevel();
                if (PlayerPrefs.HasKey(KeyPreset))
                {
                    int index = Array.IndexOf(QualitySettings.names, PlayerPrefs.GetString(KeyPreset));
                    if (index >= 0) QualitySettings.SetQualityLevel(index, true);
                }
                ApplyOverrides();
#if UNITY_STANDALONE && !UNITY_EDITOR
                int w = PlayerPrefs.GetInt(KeyWidth, 0), h = PlayerPrefs.GetInt(KeyHeight, 0);
                if (w > 0 && h > 0)
                {
                    var mode = (FullScreenMode)PlayerPrefs.GetInt(KeyFullScreenMode, (int)Screen.fullScreenMode);
                    Screen.SetResolution(w, h, mode);
                }
#endif
            }
            catch (Exception e)
            {
                Debug.LogWarning("[FrogBox] Could not apply saved graphics settings: " + e.Message);
            }
        }
    }
}
