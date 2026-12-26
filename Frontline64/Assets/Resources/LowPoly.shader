Shader "Frontline64/LowPoly"
{
    Properties { _Color ("Farbe", Color) = (1,1,1,1) }
    SubShader
    {
        Tags { "RenderType"="Opaque" }
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile_fog
            #include "UnityCG.cginc"

            fixed4 _Color;

            struct appdata { float4 vertex : POSITION; float3 normal : NORMAL; };
            struct v2f { float4 pos : SV_POSITION; fixed3 light : COLOR0; UNITY_FOG_COORDS(0) };

            v2f vert (appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                float3 n = UnityObjectToWorldNormal(v.normal);
                float sun = saturate(dot(n, normalize(float3(0.4, 0.8, 0.3))));
                float sky = n.y * 0.5 + 0.5;
                o.light = sun * fixed3(0.75, 0.70, 0.60) + lerp(fixed3(0.28,0.26,0.24), fixed3(0.45,0.50,0.60), sky);
                UNITY_TRANSFER_FOG(o, o.pos);
                return o;
            }

            fixed4 frag (v2f i) : SV_Target
            {
                fixed4 c = fixed4(_Color.rgb * i.light, 1);
                UNITY_APPLY_FOG(i.fogCoord, c);
                return c;
            }
            ENDCG
        }
    }
}
