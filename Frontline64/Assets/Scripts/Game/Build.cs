using System.Collections.Generic;
using UnityEngine;

namespace Frontline64.Game
{
    /// <summary>Kleine Helfer, um Low-Poly-Körper zur Laufzeit zu erzeugen.</summary>
    public static class Build
    {
        static readonly Dictionary<Color, Material> materials = new Dictionary<Color, Material>();
        static Shader shader;

        public static Material Mat(Color color)
        {
            if (!materials.TryGetValue(color, out var material) || material == null)
            {
                if (shader == null) shader = Resources.Load<Shader>("LowPoly");
                material = new Material(shader) { color = color };
                materials[color] = material;
            }
            return material;
        }

        public static GameObject Box(string name, Transform parent, Vector3 localPosition, Vector3 size, Color color, bool solid = true)
        {
            var box = GameObject.CreatePrimitive(PrimitiveType.Cube);
            box.name = name;
            box.transform.SetParent(parent, false);
            box.transform.localPosition = localPosition;
            box.transform.localScale = size;
            box.GetComponent<Renderer>().sharedMaterial = Mat(color);
            if (!solid)
            {
                var collider = box.GetComponent<Collider>();
                collider.enabled = false;
                Object.Destroy(collider);
            }
            return box;
        }
    }
}
