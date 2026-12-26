using UnityEngine;

namespace Frontkante.Game
{
    [RequireComponent(typeof(Soldier))]
    public sealed class PlayerController : MonoBehaviour
    {
        const float Walk = 4.6f, Sprint = 7.2f, Crouch = 2.4f, Gravity = 18f, JumpSpeed = 6f;
        const float Sensitivity = 2.0f;

        public Soldier Soldier;
        public bool Aiming { get; private set; }
        public float HitMarkerTime = -10f;
        public bool HitMarkerKill;

        CharacterController controller;
        Camera view;
        Transform gun;
        AudioSource ownSound;
        float yaw, pitch, verticalSpeed, recoil;

        public void Init(Soldier soldier, Camera camera)
        {
            Soldier = soldier;
            view = camera;
            controller = gameObject.AddComponent<CharacterController>();
            controller.radius = 0.35f;
            controller.height = 1.8f;
            controller.center = new Vector3(0, 0.9f, 0);

            view.transform.SetParent(transform, false);
            view.nearClipPlane = 0.05f;
            gun = new GameObject("Waffe").transform;
            gun.SetParent(view.transform, false);
            var metal = new Color(0.14f, 0.14f, 0.16f);
            var wood = new Color(0.40f, 0.28f, 0.16f);
            Build.Box("Gehäuse", gun, new Vector3(0, 0, 0), new Vector3(0.07f, 0.10f, 0.40f), metal, false);
            Build.Box("Lauf", gun, new Vector3(0, 0.02f, 0.34f), new Vector3(0.03f, 0.03f, 0.30f), metal, false);
            Build.Box("Magazin", gun, new Vector3(0, -0.11f, 0.05f), new Vector3(0.05f, 0.16f, 0.08f), metal, false);
            Build.Box("Schaft", gun, new Vector3(0, -0.02f, -0.28f), new Vector3(0.06f, 0.09f, 0.18f), wood, false);
            Build.Box("Visier", gun, new Vector3(0, 0.075f, -0.05f), new Vector3(0.012f, 0.05f, 0.012f), metal, false);

            ownSound = gameObject.AddComponent<AudioSource>();
        }

        public void Spawned(Vector3 position)
        {
            controller.enabled = false;
            Soldier.Spawn(position);
            controller.enabled = true;
            yaw = position.z < 0 ? 0f : 180f;
            pitch = 0f;
            verticalSpeed = 0f;
            recoil = 0f;
            Soldier.SetStance(1.62f);
        }

        void Update()
        {
            if (!Soldier.Alive || Match.Instance.Paused) { Aiming = false; return; }
            float dt = Time.deltaTime;

            yaw += Input.GetAxisRaw("Mouse X") * Sensitivity * (Aiming ? 0.6f : 1f);
            pitch -= Input.GetAxisRaw("Mouse Y") * Sensitivity * (Aiming ? 0.6f : 1f);
            pitch = Mathf.Clamp(pitch, -85f, 85f);
            recoil = Mathf.MoveTowards(recoil, 0f, 9f * dt);
            transform.rotation = Quaternion.Euler(0, yaw, 0);

            bool crouching = Input.GetKey(KeyCode.LeftControl) || Input.GetKey(KeyCode.C);
            Aiming = Input.GetMouseButton(1) && !Soldier.Weapon.Reloading;
            float eye = Mathf.MoveTowards(Soldier.EyeHeight, crouching ? 1.15f : 1.62f, 4f * dt);
            Soldier.SetStance(eye);
            controller.height = eye + 0.18f;
            controller.center = new Vector3(0, controller.height * 0.5f, 0);

            float x = (Input.GetKey(KeyCode.D) ? 1 : 0) - (Input.GetKey(KeyCode.A) ? 1 : 0);
            float z = (Input.GetKey(KeyCode.W) ? 1 : 0) - (Input.GetKey(KeyCode.S) ? 1 : 0);
            var move = transform.rotation * new Vector3(x, 0, z).normalized;
            bool sprinting = Input.GetKey(KeyCode.LeftShift) && z > 0 && !Aiming && !crouching;
            float speed = crouching ? Crouch : sprinting ? Sprint : Aiming ? Walk * 0.65f : Walk;

            if (controller.isGrounded)
            {
                verticalSpeed = -2f;
                if (Input.GetKeyDown(KeyCode.Space) && !crouching) verticalSpeed = JumpSpeed;
            }
            verticalSpeed -= Gravity * dt;
            controller.Move((move * speed + Vector3.up * verticalSpeed) * dt);

            view.transform.localPosition = new Vector3(0, eye, 0);
            view.transform.localRotation = Quaternion.Euler(pitch - recoil, 0, 0);
            view.fieldOfView = Mathf.MoveTowards(view.fieldOfView, Aiming ? 50f : 75f, 220f * dt);
            var gunTarget = Aiming ? new Vector3(0, -0.105f, 0.38f) : new Vector3(0.2f, -0.2f, 0.45f);
            gun.localPosition = Vector3.Lerp(gun.localPosition, gunTarget, 18f * dt);
            gun.localRotation = Quaternion.Euler(Soldier.Weapon.Reloading ? 35f : 0f, 0, 0);

            if (Input.GetKeyDown(KeyCode.R) && Soldier.Weapon.StartReload()) ownSound.PlayOneShot(Effects.Click, 0.8f);
            if (Input.GetMouseButton(0) && !sprinting) Shoot();
        }

        void Shoot()
        {
            var weapon = Soldier.Weapon;
            if (Input.GetMouseButtonDown(0) && weapon.InMagazine == 0) ownSound.PlayOneShot(Effects.Click, 0.8f);
            if (!weapon.TryFire())
            {
                if (weapon.InMagazine == 0) weapon.StartReload();
                return;
            }
            float spread = Aiming ? weapon.Stats.AimSpreadDegrees : weapon.Stats.HipSpreadDegrees;
            if (!controller.isGrounded) spread *= 2.5f;
            var direction = Combat.Spread(view.transform.forward, spread);
            var end = Combat.Fire(Soldier, view.transform.position, direction, 1f, (target, headshot, killed) =>
            {
                HitMarkerTime = Time.time;
                HitMarkerKill = killed;
                ownSound.PlayOneShot(Effects.Click, 1f);
            });
            Effects.Tracer(gun.TransformPoint(new Vector3(0, 0.02f, 0.5f)), end);
            ownSound.PlayOneShot(Effects.Shot, 0.5f);
            recoil += weapon.Stats.RecoilDegrees * (Aiming ? 0.7f : 1f);
            yaw += Random.Range(-0.2f, 0.2f);
        }
    }
}
