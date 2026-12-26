using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace Frontline64.EditorTools
{
    /// <summary>Baut die Windows-Version, per Menü oder per -executeMethod Frontline64.EditorTools.WindowsBuild.Run</summary>
    public static class WindowsBuild
    {
        const string ScenePath = "Assets/Start.unity";

        [MenuItem("Frontline 64/Windows-Version bauen")]
        public static void Run()
        {
            // Die Szene bleibt leer, das Spiel baut sich beim Start selbst auf
            if (!File.Exists(ScenePath))
            {
                var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
                EditorSceneManager.SaveScene(scene, ScenePath);
            }
            var report = BuildPipeline.BuildPlayer(new BuildPlayerOptions
            {
                scenes = new[] { ScenePath },
                locationPathName = "Build/Frontline64.exe",
                target = BuildTarget.StandaloneWindows64,
                options = BuildOptions.None
            });
            var ok = report.summary.result == BuildResult.Succeeded;
            Debug.Log("Frontline 64 Build: " + report.summary.result);
            if (Application.isBatchMode) EditorApplication.Exit(ok ? 0 : 1);
        }
    }
}
