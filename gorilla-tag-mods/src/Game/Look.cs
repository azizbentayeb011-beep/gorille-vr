using UnityEngine;

namespace GorillaModPack.Game
{
    /// <summary>Materials and primitives that render in the game's pipeline.</summary>
    internal static class Look
    {
        private static Shader _shader;

        public static Material Paint(Color color)
        {
            if (!_shader)
                foreach (string name in new[] { "Universal Render Pipeline/Unlit", "GorillaTag/UberShader", "Unlit/Color", "Sprites/Default", "GUI/Text Shader" })
                    if (_shader = Shader.Find(name)) break;
            if (!_shader) return null;
            var material = new Material(_shader);
            SetColor(material, color);
            return material;
        }

        public static void SetColor(Material material, Color color)
        {
            if (!material) return;
            if (material.HasProperty("_BaseColor")) material.SetColor("_BaseColor", color);
            if (material.HasProperty("_Color")) material.SetColor("_Color", color);
        }

        public static GameObject Shape(PrimitiveType type, string name, Material material, bool solid)
        {
            GameObject shape = GameObject.CreatePrimitive(type);
            shape.name = name;
            if (material) shape.GetComponent<Renderer>().sharedMaterial = material;
            if (!solid)
            {
                Collider collider = shape.GetComponent<Collider>();
                collider.enabled = false; // Destroy only happens at the end of the frame
                Object.Destroy(collider);
            }
            return shape;
        }
    }
}
