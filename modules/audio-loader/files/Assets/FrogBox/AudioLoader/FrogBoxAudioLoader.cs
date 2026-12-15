// FrogBox Unity Pack - optional module "audio-loader" (pack-managed).
// Loads AudioClips by logical name at runtime, so audio can be added or replaced without rebuilding.
// Lookup order for Load("music/theme"):
//   1. Override folder: <project>/custom/audio (Editor) or custom/audio next to the game executable
//      (Windows/Linux/macOS standalone).                     -> music/theme.ogg|.wav|.mp3
//   2. StreamingAssets/Audio/                                -> music/theme.ogg|.wav|.mp3
//   3. Resources/Audio/                                      -> Resources.Load("Audio/music/theme")
//   4. The fallback clip passed by the caller (may be null).
// Missing or undecodable files only log a warning; the callback always runs exactly once, possibly with null.
// Requires the built-in modules "Audio" and "Unity Web Request Audio" (enabled by default).
using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Networking;

namespace FrogBox.AudioLoader
{
    public static class FrogBoxAudioLoader
    {
        public static readonly string[] Extensions = { ".ogg", ".wav", ".mp3" };
        public const string StreamingFolder = "Audio";
        public const string ResourcesFolder = "Audio";

        static readonly Dictionary<string, AudioClip> s_cache = new Dictionary<string, AudioClip>(StringComparer.OrdinalIgnoreCase);
        static readonly HashSet<string> s_warned = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        static readonly HashSet<AudioClip> s_external = new HashSet<AudioClip>();
        static string s_overrideRoot;
        static bool s_overrideRootResolved;
        static FrogBoxAudioLoaderRunner s_runner;

        /// <summary>External override folder (null when unsupported on this platform). Settable for tests.</summary>
        public static string OverrideRoot
        {
            get
            {
                if (!s_overrideRootResolved)
                {
                    s_overrideRoot = ResolveOverrideRoot();
                    s_overrideRootResolved = true;
                }
                return s_overrideRoot;
            }
            set
            {
                s_overrideRoot = value;
                s_overrideRootResolved = true;
            }
        }

        /// <summary>Load by logical name (e.g. "sfx/jump"); result is cached for the session.</summary>
        public static void Load(string name, Action<AudioClip> onLoaded, AudioClip fallback = null)
        {
            if (TryGetCached(name, out AudioClip cached))
            {
                Invoke(onLoaded, cached);
                return;
            }
            GetRunner().StartCoroutine(LoadRoutine(name, onLoaded, fallback));
        }

        /// <summary>Coroutine form, for callers that want to yield on it.</summary>
        public static IEnumerator LoadRoutine(string name, Action<AudioClip> onLoaded, AudioClip fallback = null)
        {
            if (string.IsNullOrEmpty(name))
            {
                Invoke(onLoaded, fallback);
                yield break;
            }
            string key = Normalize(name);
            if (TryGetCached(key, out AudioClip cached))
            {
                Invoke(onLoaded, cached);
                yield break;
            }

            AudioClip clip = null;

            string root = OverrideRoot;
            if (!string.IsNullOrEmpty(root))
            {
                foreach (string ext in Extensions)
                {
                    string path = Path.Combine(root, key + ext);
                    if (!File.Exists(path)) continue;
                    yield return LoadFromUri(new Uri(path).AbsoluteUri, ext, key, c => clip = c);
                    if (clip != null) break;
                }
            }

            if (clip == null)
            {
                string streaming = Path.Combine(Application.streamingAssetsPath, StreamingFolder);
                bool isUrl = streaming.Contains("://"); // Android / WebGL: cannot probe with File.Exists
                foreach (string ext in Extensions)
                {
                    string path = Path.Combine(streaming, key + ext);
                    if (!isUrl && !File.Exists(path)) continue;
                    string uri = isUrl ? path.Replace('\\', '/') : new Uri(path).AbsoluteUri;
                    yield return LoadFromUri(uri, ext, key, c => clip = c, quietIfMissing: isUrl);
                    if (clip != null) break;
                }
            }

            if (clip == null) clip = Resources.Load<AudioClip>(ResourcesFolder + "/" + key);

            if (clip != null)
            {
                s_cache[key] = clip;
            }
            else
            {
                clip = fallback;
                if (clip == null && s_warned.Add(key))
                {
                    Debug.LogWarning("[FrogBox] Audio '" + key + "' not found; continuing without it.");
                }
            }
            Invoke(onLoaded, clip);
        }

        /// <summary>Packaged (Resources/Audio) clip only, synchronous. Returns null when missing.</summary>
        public static AudioClip LoadPackaged(string name)
        {
            return string.IsNullOrEmpty(name) ? null : Resources.Load<AudioClip>(ResourcesFolder + "/" + Normalize(name));
        }

        public static bool TryGetCached(string name, out AudioClip clip)
        {
            clip = null;
            if (string.IsNullOrEmpty(name)) return false;
            return s_cache.TryGetValue(Normalize(name), out clip) && clip != null;
        }

        /// <summary>Forget cached clips; externally loaded clips are destroyed when destroyLoaded is true.</summary>
        public static void ClearCache(bool destroyLoaded = false)
        {
            if (destroyLoaded)
            {
                // Only clips created from external files; Resources clips are assets and must not be destroyed.
                foreach (AudioClip clip in s_external)
                {
                    if (clip != null) UnityEngine.Object.Destroy(clip);
                }
            }
            s_external.Clear();
            s_cache.Clear();
            s_warned.Clear();
        }

        static IEnumerator LoadFromUri(string uri, string ext, string key, Action<AudioClip> result, bool quietIfMissing = false)
        {
            AudioType type = ext == ".ogg" ? AudioType.OGGVORBIS : ext == ".wav" ? AudioType.WAV : AudioType.MPEG;
            using (UnityWebRequest request = UnityWebRequestMultimedia.GetAudioClip(uri, type))
            {
                yield return request.SendWebRequest();
#if UNITY_2020_2_OR_NEWER
                bool failed = request.result != UnityWebRequest.Result.Success;
#else
                bool failed = request.isNetworkError || request.isHttpError;
#endif
                if (failed)
                {
                    if (!quietIfMissing) Debug.LogWarning("[FrogBox] Could not read audio '" + uri + "': " + request.error);
                    result(null);
                    yield break;
                }
                AudioClip clip = null;
                try
                {
                    clip = DownloadHandlerAudioClip.GetContent(request);
                }
                catch (Exception e)
                {
                    Debug.LogWarning("[FrogBox] Invalid audio file '" + uri + "': " + e.Message);
                }
                if (clip != null && (clip.loadState == AudioDataLoadState.Failed || clip.length <= 0f))
                {
                    Debug.LogWarning("[FrogBox] Audio file could not be decoded, using fallback: " + uri);
                    UnityEngine.Object.Destroy(clip);
                    clip = null;
                }
                if (clip != null)
                {
                    clip.name = key;
                    s_external.Add(clip);
                }
                result(clip);
            }
        }

        static string ResolveOverrideRoot()
        {
            try
            {
#if UNITY_EDITOR
                return Path.GetFullPath(Path.Combine(Application.dataPath, "..", "custom", "audio"));
#elif UNITY_STANDALONE_WIN || UNITY_STANDALONE_LINUX
                // dataPath = <game dir>/<Name>_Data
                return Path.Combine(Path.GetDirectoryName(Application.dataPath), "custom", "audio");
#elif UNITY_STANDALONE_OSX
                // dataPath = <game dir>/<Name>.app/Contents
                return Path.Combine(Path.GetDirectoryName(Path.GetDirectoryName(Application.dataPath)), "custom", "audio");
#else
                return null;
#endif
            }
            catch (Exception e)
            {
                Debug.LogWarning("[FrogBox] Audio override folder unavailable: " + e.Message);
                return null;
            }
        }

        static string Normalize(string name)
        {
            string n = name.Replace('\\', '/').Trim('/');
            string ext = Path.GetExtension(n);
            if (!string.IsNullOrEmpty(ext) && Array.IndexOf(Extensions, ext.ToLowerInvariant()) >= 0) n = n.Substring(0, n.Length - ext.Length);
            return n;
        }

        static void Invoke(Action<AudioClip> callback, AudioClip clip)
        {
            if (callback == null) return;
            try { callback(clip); }
            catch (Exception e) { Debug.LogException(e); }
        }

        static FrogBoxAudioLoaderRunner GetRunner()
        {
            if (s_runner == null)
            {
                var go = new GameObject("[FrogBox] AudioLoader");
                go.hideFlags = HideFlags.HideInHierarchy;
                UnityEngine.Object.DontDestroyOnLoad(go);
                s_runner = go.AddComponent<FrogBoxAudioLoaderRunner>();
            }
            return s_runner;
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            s_cache.Clear();
            s_warned.Clear();
            s_external.Clear();
            s_overrideRootResolved = false;
            s_overrideRoot = null;
            s_runner = null;
        }
    }
}
