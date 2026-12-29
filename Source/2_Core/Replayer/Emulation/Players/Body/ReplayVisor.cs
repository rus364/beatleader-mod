using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace BeatLeader.Replayer.Emulation {
    // The hidden avatar joint still receives every recorded head pose.
    // Keep the visor beside it so it inherits the replay space, not the avatar's scale.
    public sealed class ReplayVisor : MonoBehaviour {
        Transform joint;
        Transform viewer;
        Mesh mesh;
        Material glass;
        MeshRenderer view;
        List<Vector3> points;
        List<Color> colors;
        List<int> indices;

        public static void Show(GameObject head, bool visible, object battleSettings) {
            var parent = head.transform.parent;
            var existing = parent.Find("ReplayVisor");
            if (battleSettings != null) {
                if (existing) existing.gameObject.SetActive(false);
                head.SetActive(visible);
                return;
            }
            head.SetActive(false);
            if (!visible || existing) {
                if (existing) existing.gameObject.SetActive(visible);
                return;
            }
            var shader = Shader.Find("Hidden/Internal-Colored");
            if (!shader) return;
            var obj = new GameObject("ReplayVisor");
            obj.layer = head.layer;
            obj.transform.SetParent(parent, false);
            var visor = (ReplayVisor)obj.AddComponent(typeof(ReplayVisor));
            visor.joint = head.transform;
            visor.Build(shader);
            visor.LateUpdate();
        }

        void Start() {
            var camera = GameObject.Find("ReplayerViewCamera");
            if (camera) viewer = camera.transform;
        }
        void LateUpdate() {
            if (!joint || !view) return;
            transform.SetPositionAndRotation(joint.position, joint.rotation);
            // Suppress the shell when the spectator moves inside it.
            view.enabled = !viewer || (viewer.position - joint.position).sqrMagnitude > .0625f;
        }
        void OnDestroy() {
            if (mesh) Destroy(mesh);
            if (glass) Destroy(glass);
        }

        // Dimensions in millimetres. Every ribbon, lens and seam shares one draw.
        void Pair(Vector3 a, Vector3 b, Color ca, Color cb, int step) {
            int n = points.Count;
            points.Add(a * .001f); points.Add(b * .001f);
            colors.Add(ca); colors.Add(cb);
            if (step == 0) return;
            indices.Add(n-2); indices.Add(n-1); indices.Add(n);
            indices.Add(n); indices.Add(n-1); indices.Add(n+1);
        }
        static float Round(float x) { return Mathf.Sign(x) * Mathf.Pow(Mathf.Abs(x), .56f); }
        static Vector3 Rim(float t, float scale, float z) {
            float x = Round(Mathf.Cos(t)), y = Round(Mathf.Sin(t));
            float notch = Mathf.Max(0, 1 - Mathf.Abs(x)*3.8f);
            return new Vector3(94*x*scale, (46*y + (y<0 ? 14*notch*notch : 0))*scale, z-18*x*x*scale);
        }
        void Shell(float s1, float z1, float s2, float z2, Color a, Color b) {
            for (int i=0; i<=80; i++) {
                float t=i*Mathf.PI/40;
                Pair(Rim(t,s1,z1), Rim(t,s2,z2), a,b,i);
            }
        }
        void Lens(float cx, float cy, float z, float r, float width, Color c) {
            for (int i=0; i<=48; i++) {
                float t=i*Mathf.PI/24;
                var delta = new Vector3(Mathf.Cos(t), Mathf.Sin(t), 0);
                var center = new Vector3(cx,cy,z);
                Pair(center+delta*r,center+delta*(r-width),c,c,i);
            }
        }
        static Vector3 Band(float t) {
            return new Vector3(96*Mathf.Cos(t), 4+10*Mathf.Sin(t), 12-184*Mathf.Sin(t));
        }
        void Build(Shader shader) {
            points=new List<Vector3>(); colors=new List<Color>(); indices=new List<int>();
            var ice=new Color(.72f,.97f,1,.48f);
            var blue=new Color(.12f,.67f,.94f,.27f);
            var tint=new Color(.1f,.5f,.76f,.09f);
            var mist=new Color(.52f,.91f,1,.14f);
            Shell(.93f,12,1,24,blue,mist);
            Shell(1,24,1,54,mist,blue);
            Shell(1,54,.96f,61,blue,ice);
            Shell(.96f,61,.93f,62,ice,ice);
            Shell(.93f,62,0,62,tint,mist);
            Shell(.93f,12,.905f,12,ice,ice);
            for (int side=-1; side<=1; side+=2) {
                Lens(33*side,0,14,25,3,blue);
                Lens(33*side,0,14,22,1.5f,ice);
                Lens(33*side,0,14,20,20,tint);
                Lens(64*side,13,56,5,2,ice);
                Lens(64*side,-13,56,5,2,ice);
            }
            for (int i=0; i<=64; i++) {
                var p=Band(i*Mathf.PI/64);
                Pair(p-Vector3.up*11,p+Vector3.up*11,mist,blue,i);
            }
            for (int i=0; i<=64; i++) {
                var p=Band(i*Mathf.PI/64);
                Pair(p+Vector3.up*10,p+Vector3.up*12,ice,ice,i);
            }
            for (int i=0; i<=48; i++) {
                float t=i*Mathf.PI/48;
                var p=new Vector3(0, 44+76*Mathf.Sin(t)-30*i/48f, -74+98*Mathf.Cos(t));
                Pair(p-Vector3.right*10,p+Vector3.right*10,blue,mist,i);
            }
            Lens(0,14,-173,16,4,blue);
            Lens(0,14,-174,12,1.5f,ice);
            mesh=new Mesh { name="Replay visor" };
            mesh.SetVertices(points); mesh.SetColors(colors); mesh.SetTriangles(indices,0);
            mesh.UploadMeshData(true);
            points=null; colors=null; indices=null;
            glass=new Material(shader) { name="Replay glass", renderQueue=3010 };
            glass.SetInt("_SrcBlend",5); glass.SetInt("_DstBlend",10);
            glass.SetInt("_ZWrite",0); glass.SetInt("_ZTest",4); glass.SetInt("_Cull",0);
            glass.SetColor("_Color", Color.white);
            gameObject.AddComponent<MeshFilter>().sharedMesh=mesh;
            view=gameObject.AddComponent<MeshRenderer>();
            view.shadowCastingMode=ShadowCastingMode.Off;
            view.receiveShadows=false;
            view.sharedMaterial=glass;
        }
    }
}
