// FrogBox Unity Pack - optional module "perf-overlay" (pack-managed).
// F9 toggles a small performance overlay. Uses IMGUI, so it works with Built-in, URP and HDRP and needs no
// Canvas, TextMeshPro or scene setup: it creates itself after the first scene loads (hidden until F9).
// Works with the legacy Input Manager and/or the Input System package.
// Define FROGBOX_PERF_OVERLAY_DISABLE (Player > Scripting Define Symbols) to strip the auto-start.
using System;
using UnityEngine;
using UnityEngine.Profiling;
using UnityEngine.Rendering;
#if UNITY_2020_2_OR_NEWER
using Unity.Profiling;
#endif
#if ENABLE_INPUT_SYSTEM && FROGBOX_INPUT_SYSTEM
using UnityEngine.InputSystem;
#endif

namespace FrogBox.PerfOverlay
{
    [AddComponentMenu("")]
    public sealed class FrogBoxPerfOverlay : MonoBehaviour
    {
        const int SampleCount = 120;
        const float RefreshInterval = 0.25f;

#pragma warning disable 0414 // unused when FROGBOX_PERF_OVERLAY_DISABLE strips the bootstrap
        static FrogBoxPerfOverlay s_instance;
#pragma warning restore 0414

        /// <summary>Show or hide the overlay from code (e.g. a debug menu).</summary>
        public static bool Visible { get; set; }

        readonly float[] _frameTimes = new float[SampleCount];
        int _index;
        int _filled;
        float _refreshTimer;
        string _text = string.Empty;
        GUIStyle _style;
#if UNITY_2020_2_OR_NEWER
        ProfilerRecorder _drawCalls;
        ProfilerRecorder _batches;
#endif

#if !FROGBOX_PERF_OVERLAY_DISABLE
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        static void Bootstrap()
        {
            if (s_instance != null) return;
            var go = new GameObject("[FrogBox] PerfOverlay");
            DontDestroyOnLoad(go);
            s_instance = go.AddComponent<FrogBoxPerfOverlay>();
        }
#endif

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            s_instance = null;
            Visible = false;
        }

        void OnEnable()
        {
#if UNITY_2020_2_OR_NEWER
            // Render counters are only populated in the Editor and Development builds.
            _drawCalls = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Draw Calls Count");
            _batches = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Batches Count");
#endif
        }

        void OnDisable()
        {
#if UNITY_2020_2_OR_NEWER
            _drawCalls.Dispose();
            _batches.Dispose();
#endif
        }

        void Update()
        {
            _frameTimes[_index] = Time.unscaledDeltaTime;
            _index = (_index + 1) % SampleCount;
            if (_filled < SampleCount) _filled++;

            if (TogglePressed()) Visible = !Visible;
            if (!Visible) return;

            _refreshTimer -= Time.unscaledDeltaTime;
            if (_refreshTimer <= 0f)
            {
                _refreshTimer = RefreshInterval;
                _text = BuildText();
            }
        }

        static bool TogglePressed()
        {
#if ENABLE_INPUT_SYSTEM && FROGBOX_INPUT_SYSTEM
            Keyboard kb = Keyboard.current;
            return kb != null && kb.f9Key.wasPressedThisFrame;
#elif ENABLE_LEGACY_INPUT_MANAGER
            return Input.GetKeyDown(KeyCode.F9);
#else
            return false;
#endif
        }

        string BuildText()
        {
            if (_filled == 0) return string.Empty;
            float sum = 0f, worst = 0f, best = float.MaxValue;
            for (int i = 0; i < _filled; i++)
            {
                float t = _frameTimes[i];
                sum += t;
                if (t > worst) worst = t;
                if (t < best) best = t;
            }
            float avg = sum / _filled;
            float fps = avg > 0f ? 1f / avg : 0f;

            const float mb = 1024f * 1024f;
            RenderPipelineAsset rp = GraphicsSettings.currentRenderPipeline;
            string pipeline = rp != null ? rp.GetType().Name : "Built-in";
            string[] quality = QualitySettings.names;
            int q = QualitySettings.GetQualityLevel();

            var sb = new System.Text.StringBuilder(256);
            sb.AppendFormat("FPS {0:0}  ({1:0.0} ms)   min {2:0} / max {3:0}\n",
                fps, avg * 1000f, worst > 0f ? 1f / worst : 0f, best > 0f && best < float.MaxValue ? 1f / best : 0f);
            sb.AppendFormat("Worst frame {0:0.0} ms (last {1} frames)\n", worst * 1000f, _filled);
            sb.AppendFormat("Memory {0:0} MB alloc / {1:0} MB reserved / GC {2:0} MB\n",
                Profiler.GetTotalAllocatedMemoryLong() / mb, Profiler.GetTotalReservedMemoryLong() / mb, GC.GetTotalMemory(false) / mb);
#if UNITY_2020_2_OR_NEWER
            if (_drawCalls.Valid && _drawCalls.LastValue > 0)
                sb.AppendFormat("Draw calls {0}  Batches {1}\n", _drawCalls.LastValue, _batches.Valid ? _batches.LastValue : 0);
#endif
            sb.AppendFormat("{0}x{1}  vSync {2}  target {3}\n", Screen.width, Screen.height, QualitySettings.vSyncCount,
                Application.targetFrameRate < 0 ? "default" : Application.targetFrameRate.ToString());
            sb.AppendFormat("Quality {0}  Pipeline {1}\n", q >= 0 && q < quality.Length ? quality[q] : "?", pipeline);
            sb.Append(SystemInfo.graphicsDeviceName).Append("  [F9]");
            return sb.ToString();
        }

        void OnGUI()
        {
            if (!Visible || string.IsNullOrEmpty(_text)) return;
            float scale = Mathf.Max(1f, Screen.height / 1080f);
            if (_style == null)
            {
                _style = new GUIStyle(GUI.skin.label) { richText = false, wordWrap = false };
                _style.normal.textColor = Color.white;
            }
            _style.fontSize = Mathf.RoundToInt(14 * scale);
            Vector2 size = _style.CalcSize(new GUIContent(_text));
            float pad = 6f * scale;
            var box = new Rect(8f * scale, 8f * scale, size.x + pad * 2f, size.y + pad * 2f);
            Color previous = GUI.color;
            GUI.color = new Color(0f, 0f, 0f, 0.7f);
            GUI.DrawTexture(box, Texture2D.whiteTexture);
            GUI.color = previous;
            GUI.Label(new Rect(box.x + pad, box.y + pad, size.x, size.y), _text, _style);
        }
    }
}
