// FrogBox Unity Pack - headless build entry point (pack-managed; editor-only, not included in players).
// Invoked by .frogbox/scripts/build.ps1 via -executeMethod. Builds the scenes enabled in Build Settings.
using System;
using System.Linq;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEngine;

namespace FrogBox.EditorTools
{
    public static class FrogBoxBuildRunner
    {
        public static void Build()
        {
            int code;
            try
            {
                code = Run();
            }
            catch (Exception e)
            {
                Debug.LogError("[FrogBox] Build exception: " + e);
                code = 1;
            }
            EditorApplication.Exit(code);
        }

        static int Run()
        {
            string location = GetArg("-frogboxLocation");
            if (string.IsNullOrEmpty(location))
            {
                Debug.LogError("[FrogBox] Missing -frogboxLocation argument.");
                return 2;
            }

            BuildTarget target = EditorUserBuildSettings.activeBuildTarget;
            string targetName = GetArg("-frogboxTarget");
            if (!string.IsNullOrEmpty(targetName) && !Enum.TryParse(targetName, true, out target))
            {
                Debug.LogError("[FrogBox] Unknown build target: " + targetName);
                return 2;
            }

            string[] scenes = EditorBuildSettings.scenes
                .Where(s => s != null && s.enabled && !string.IsNullOrEmpty(s.path))
                .Select(s => s.path)
                .ToArray();
            if (scenes.Length == 0)
            {
                Debug.LogError("[FrogBox] No enabled scenes in Build Settings. Add at least one scene.");
                return 3;
            }

            bool development = Environment.GetCommandLineArgs().Contains("-frogboxDevelopment");
            var options = new BuildPlayerOptions
            {
                scenes = scenes,
                locationPathName = location,
                target = target,
                targetGroup = BuildPipeline.GetBuildTargetGroup(target),
                options = development ? BuildOptions.Development : BuildOptions.None
            };

            Debug.Log("[FrogBox] Building " + target + (development ? " (development)" : "") + " with " + scenes.Length + " scene(s) -> " + location);
            BuildReport report = BuildPipeline.BuildPlayer(options);
            BuildSummary summary = report.summary;
            Debug.Log("[FrogBox] Build result: " + summary.result
                + " | errors " + summary.totalErrors
                + " | warnings " + summary.totalWarnings
                + " | size " + (summary.totalSize / (1024 * 1024)) + " MB"
                + " | time " + summary.totalTime);
            return summary.result == BuildResult.Succeeded ? 0 : 4;
        }

        static string GetArg(string name)
        {
            string[] args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
            {
                if (string.Equals(args[i], name, StringComparison.OrdinalIgnoreCase))
                {
                    return args[i + 1];
                }
            }
            return null;
        }
    }
}
