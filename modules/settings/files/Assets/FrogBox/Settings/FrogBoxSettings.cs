// FrogBox Unity Pack - optional module "settings" (pack-managed).
// Small key/value settings store saved as JSON in Application.persistentDataPath/settings.json.
// Never throws: a missing or corrupt file means defaults (a corrupt file is kept as settings.json.corrupt).
// Saves atomically (temp file + replace) and automatically on application quit when there are changes.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using UnityEngine;

namespace FrogBox.Settings
{
    public static class FrogBoxSettings
    {
        public const string FileName = "settings.json";

        [Serializable]
        class Entry
        {
            public string key;
            public string value;
        }

        [Serializable]
        class Data
        {
            public int version = 1;
            public List<Entry> entries = new List<Entry>();
        }

        static Dictionary<string, string> s_values;
        static bool s_dirty;
        static string s_filePath;

        /// <summary>Raised with the key after a value is set or removed.</summary>
        public static event Action<string> Changed;

        /// <summary>Settings file location. Settable (before first use) for tests.</summary>
        public static string FilePath
        {
            get { return s_filePath ?? Path.Combine(Application.persistentDataPath, FileName); }
            set { s_filePath = value; s_values = null; }
        }

        public static bool HasUnsavedChanges { get { return s_dirty; } }

        public static bool Has(string key) { EnsureLoaded(); return key != null && s_values.ContainsKey(key); }

        public static string GetString(string key, string defaultValue = "")
        {
            EnsureLoaded();
            string v;
            return key != null && s_values.TryGetValue(key, out v) ? v : defaultValue;
        }

        public static int GetInt(string key, int defaultValue = 0)
        {
            int v;
            return int.TryParse(GetString(key, null), NumberStyles.Integer, CultureInfo.InvariantCulture, out v) ? v : defaultValue;
        }

        public static float GetFloat(string key, float defaultValue = 0f)
        {
            float v;
            return float.TryParse(GetString(key, null), NumberStyles.Float, CultureInfo.InvariantCulture, out v) ? v : defaultValue;
        }

        public static bool GetBool(string key, bool defaultValue = false)
        {
            bool v;
            return bool.TryParse(GetString(key, null), out v) ? v : defaultValue;
        }

        public static void SetString(string key, string value)
        {
            if (string.IsNullOrEmpty(key)) return;
            EnsureLoaded();
            string old;
            if (s_values.TryGetValue(key, out old) && old == value) return;
            s_values[key] = value ?? string.Empty;
            s_dirty = true;
            RaiseChanged(key);
        }

        public static void SetInt(string key, int value) { SetString(key, value.ToString(CultureInfo.InvariantCulture)); }

        public static void SetFloat(string key, float value) { SetString(key, value.ToString("R", CultureInfo.InvariantCulture)); }

        public static void SetBool(string key, bool value) { SetString(key, value ? "True" : "False"); }

        public static void Remove(string key)
        {
            EnsureLoaded();
            if (key != null && s_values.Remove(key))
            {
                s_dirty = true;
                RaiseChanged(key);
            }
        }

        public static void DeleteAll()
        {
            EnsureLoaded();
            s_values.Clear();
            s_dirty = true;
            Save();
        }

        /// <summary>Write to disk. Returns false (with a warning) if the file could not be written.</summary>
        public static bool Save()
        {
            EnsureLoaded();
            try
            {
                var data = new Data();
                foreach (KeyValuePair<string, string> kv in s_values) data.entries.Add(new Entry { key = kv.Key, value = kv.Value });
                string path = FilePath;
                string dir = Path.GetDirectoryName(path);
                if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                string tmp = path + ".tmp";
                File.WriteAllText(tmp, JsonUtility.ToJson(data, true));
                if (File.Exists(path)) File.Delete(path);
                File.Move(tmp, path);
                s_dirty = false;
                return true;
            }
            catch (Exception e)
            {
                Debug.LogWarning("[FrogBox] Could not save settings: " + e.Message);
                return false;
            }
        }

        /// <summary>Discard in-memory values and read the file again.</summary>
        public static void Reload()
        {
            s_values = null;
            EnsureLoaded();
        }

        static void EnsureLoaded()
        {
            if (s_values != null) return;
            s_values = new Dictionary<string, string>(StringComparer.Ordinal);
            s_dirty = false;
            string path = FilePath;
            try
            {
                if (!File.Exists(path)) return;
                Data data = JsonUtility.FromJson<Data>(File.ReadAllText(path));
                if (data == null || data.entries == null) throw new FormatException("empty or invalid settings file");
                foreach (Entry e in data.entries)
                {
                    if (e != null && !string.IsNullOrEmpty(e.key)) s_values[e.key] = e.value ?? string.Empty;
                }
            }
            catch (Exception e)
            {
                Debug.LogWarning("[FrogBox] Settings file unreadable, using defaults: " + e.Message);
                try { File.Copy(path, path + ".corrupt", true); } catch (Exception) { }
            }
        }

        static void RaiseChanged(string key)
        {
            Action<string> handler = Changed;
            if (handler == null) return;
            try { handler(key); }
            catch (Exception e) { Debug.LogException(e); }
        }

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        static void ResetStatics()
        {
            Changed = null;
            s_values = null;
            s_dirty = false;
            Application.quitting -= OnQuitting;
            Application.quitting += OnQuitting;
        }

        static void OnQuitting()
        {
            if (s_dirty) Save();
        }
    }
}
