using UnityEngine;
using Frontline64.Core;

namespace Frontline64.Game
{
    [RequireComponent(typeof(Soldier))]
    public sealed class PlayerController : MonoBehaviour
    {
        const float Walk = 4.6f, Sprint = 7.4f, Crouch = 2.4f, Gravity = 18f, JumpSpeed = 6f;
        const float Sensitivity = 2.0f;

        public Soldier Soldier;
        public bool Aiming { get; private set; }
        public float HitMarkerTime = -10f;
        public bool HitMarkerKill;
        public Vehicle Nearby { get; private set; }
        public Camera View { get; private set; }

        CharacterController controller;
        Transform gun;
        int gunShown = -1;
        AudioSource ownSound;
        float yaw, pitch, verticalSpeed, recoil, orbitYaw, orbitPitch;
        bool wasInVehicle;

        public void Init(Soldier soldier, Camera camera)
        {
            Soldier = soldier;
            View = camera;
            controller = gameObject.AddComponent<CharacterController>();
            controller.radius = 0.35f;
            controller.height = 1.8f;
            controller.center = new Vector3(0, 0.9f, 0);
            controller.enabled = false;
            View.nearClipPlane = 0.05f;
            View.farClipPlane = 600f;
            ownSound = gameObject.AddComponent<AudioSource>();
            Overview();
        }

        public void Spawned(Vector3 position)
        {
            controller.enabled = false;
            Soldier.Spawn(position);
            controller.enabled = true;
            yaw = position.z < 0 ? 0f : 180f;
            pitch = verticalSpeed = recoil = 0f;
            wasInVehicle = false;
            gunShown = -1;
            View.transform.SetParent(transform, false);
        }

        /// <summary>Blick von oben auf die Karte, solange man nicht im Gefecht ist.</summary>
        public void Overview()
        {
            controller.enabled = false;
            Aiming = false;
            Nearby = null;
            View.transform.SetParent(null, false);
            View.transform.SetPositionAndRotation(new Vector3(0, 150, -170), Quaternion.Euler(48, 0, 0));
            View.fieldOfView = 60f;
            if (gun != null) Destroy(gun.gameObject);
            gun = null;
            gunShown = -1;
        }

        public void Hit(Soldier shooter, bool killed)
        {
            if (shooter != Soldier) return;
            HitMarkerTime = Time.time;
            HitMarkerKill = killed;
            ownSound.PlayOneShot(Effects.Click, 1f);
        }

        void Update()
        {
            var match = Match.Instance;
            if (match.Paused || !Soldier.Deployed) { Aiming = false; return; }
            float dt = Time.deltaTime;

            if (Soldier.Downed)
            {
                controller.enabled = false;
                Aiming = false;
                if (gun != null) gun.gameObject.SetActive(false);
                View.transform.SetParent(transform, false);
                View.transform.localPosition = new Vector3(0, 0.35f, 0);
                View.transform.localRotation = Quaternion.Euler(-25, 0, 25);
                if (Input.GetKeyDown(KeyCode.Space)) match.GiveUp();
                return;
            }
            if (Soldier.Vehicle != null) { Drive(dt); return; }
            if (wasInVehicle)
            {
                wasInVehicle = false;
                View.transform.SetParent(transform, false);
            }
            if (!controller.enabled) controller.enabled = true;
            if (gun != null) gun.gameObject.SetActive(true);

            Look(dt);
            Move(dt);
            Equipment(dt);

            Nearby = null;
            foreach (var vehicle in match.Vehicles)
                if (vehicle.CanEnter(Soldier)) Nearby = vehicle;
            if (Nearby != null && Input.GetKeyDown(KeyCode.E))
            {
                controller.enabled = false;
                orbitYaw = Nearby.transform.eulerAngles.y;
                orbitPitch = 8f;
                Nearby.Enter(Soldier);
                wasInVehicle = true;
                Nearby = null;
                if (gun != null) gun.gameObject.SetActive(false);
                View.transform.SetParent(null, true);
            }
        }

        void Look(float dt)
        {
            float zoom = Aiming ? Soldier.Weapon.Stats.AimFieldOfView / 75f : 1f;
            yaw += Input.GetAxisRaw("Mouse X") * Sensitivity * zoom;
            pitch -= Input.GetAxisRaw("Mouse Y") * Sensitivity * zoom;
            pitch = Mathf.Clamp(pitch, -85f, 85f);
            recoil = Mathf.MoveTowards(recoil, 0f, 9f * dt);
            transform.rotation = Quaternion.Euler(0, yaw, 0);
        }

        void Move(float dt)
        {
            bool crouching = Input.GetKey(KeyCode.LeftControl) || Input.GetKey(KeyCode.C);
            Aiming = Input.GetMouseButton(1) && Soldier.Slot < 2 && !Soldier.Weapon.Reloading;
            float eye = Mathf.MoveTowards(Soldier.EyeHeight, crouching ? 1.15f : 1.62f, 4f * dt);
            Soldier.SetStance(eye);
            controller.height = eye + 0.18f;
            controller.center = new Vector3(0, controller.height * 0.5f, 0);

            float x = (Input.GetKey(KeyCode.D) ? 1 : 0) - (Input.GetKey(KeyCode.A) ? 1 : 0);
            float z = (Input.GetKey(KeyCode.W) ? 1 : 0) - (Input.GetKey(KeyCode.S) ? 1 : 0);
            var move = transform.rotation * new Vector3(x, 0, z).normalized;
            float speed = crouching ? Crouch : Sprinting ? Sprint : Aiming ? Walk * 0.65f : Walk;

            if (controller.isGrounded)
            {
                verticalSpeed = -2f;
                if (Input.GetKeyDown(KeyCode.Space) && !crouching) verticalSpeed = JumpSpeed;
            }
            verticalSpeed -= Gravity * dt;
            controller.Move((move * speed + Vector3.up * verticalSpeed) * dt);

            View.transform.localPosition = new Vector3(0, eye, 0);
            View.transform.localRotation = Quaternion.Euler(pitch - recoil, 0, 0);
            View.fieldOfView = Mathf.MoveTowards(View.fieldOfView, Aiming ? Soldier.Weapon.Stats.AimFieldOfView : 75f, 300f * dt);
        }

        bool Sprinting => Input.GetKey(KeyCode.LeftShift) && Input.GetKey(KeyCode.W) && !Aiming
            && !Input.GetKey(KeyCode.LeftControl) && !Input.GetKey(KeyCode.C);

        void Equipment(float dt)
        {
            if (Input.GetKeyDown(KeyCode.Alpha1)) Soldier.Select(0);
            if (Input.GetKeyDown(KeyCode.Alpha2)) Soldier.Select(1);
            if (Input.GetKeyDown(KeyCode.Alpha3)) Soldier.Select(2);
            if (Input.GetKeyDown(KeyCode.Alpha4)) Soldier.Select(3);
            float wheel = Input.GetAxisRaw("Mouse ScrollWheel");
            if (wheel != 0f) Soldier.Select((Soldier.Slot + (wheel < 0 ? 1 : 3)) % 4);

            UpdateViewModel(dt);
            var origin = View.transform.position;
            var forward = View.transform.forward;

            if (Input.GetKeyDown(KeyCode.G)) Gadgets.ThrowGrenade(Soldier, origin, forward);
            if (Input.GetKeyDown(KeyCode.Q)) Spot(origin, forward);

            if (Soldier.Slot >= 2)
            {
                var kind = Soldier.Slot == 2 ? Soldier.Kit.GadgetA : Soldier.Kit.GadgetB;
                if (Input.GetMouseButton(0))
                    Gadgets.Use(Soldier, kind, origin, forward, dt, Input.GetMouseButtonDown(0));
                if (kind == GadgetKind.Sprengladung && Input.GetMouseButtonDown(1)) Gadgets.Detonate(Soldier);
                return;
            }
            if (Input.GetKeyDown(KeyCode.R) && Soldier.Weapon.StartReload()) ownSound.PlayOneShot(Effects.Click, 0.8f);
            var stats = Soldier.Weapon.Stats;
            if ((stats.Automatic ? Input.GetMouseButton(0) : Input.GetMouseButtonDown(0)) && !Sprinting) Shoot();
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
            if (!controller.isGrounded) spread = spread * 2.5f + 1f;
            var direction = Combat.Spread(View.transform.forward, spread);
            var end = Combat.Fire(Soldier, weapon.Stats, View.transform.position, direction, 1f,
                (headshot, killed) => Hit(Soldier, killed));
            if (gun != null) Effects.Tracer(gun.TransformPoint(new Vector3(0, 0.02f, 0.6f)), end);
            ownSound.PlayOneShot(Effects.Shot, 0.5f);
            recoil += weapon.Stats.RecoilDegrees * (Aiming ? 0.7f : 1f);
            yaw += Random.Range(-0.2f, 0.2f);
        }

        void Spot(Vector3 origin, Vector3 forward)
        {
            Soldier best = null;
            float bestAngle = 7f;
            foreach (var other in Match.Instance.Soldiers)
            {
                if (other.Team == Soldier.Team || !other.Alive) continue;
                float angle = Vector3.Angle(forward, other.Chest - origin);
                if (angle < bestAngle && Combat.CanSee(Soldier, other)) { best = other; bestAngle = angle; }
            }
            if (best == null) return;
            best.SpottedUntil = Time.time + Soldier.Kit.SpotSeconds;
            ownSound.PlayOneShot(Effects.Click, 0.7f);
        }

        void UpdateViewModel(float dt)
        {
            int wanted = (int)Soldier.Kit.Kind * 4 + Soldier.Slot;
            if (wanted != gunShown || gun == null)
            {
                if (gun != null) Destroy(gun.gameObject);
                gun = new GameObject("Waffe").transform;
                gun.SetParent(View.transform, false);
                gun.localPosition = new Vector3(0.2f, -0.4f, 0.45f);
                gunShown = wanted;
                BuildViewModel();
            }
            var target = Aiming ? new Vector3(0, -0.105f, 0.38f) : new Vector3(0.2f, -0.2f, 0.45f);
            gun.localPosition = Vector3.Lerp(gun.localPosition, target, 18f * dt);
            gun.localRotation = Quaternion.Euler(Soldier.Slot < 2 && Soldier.Weapon.Reloading ? 35f : 0f, 0, 0);
            // Beim Zielfernrohr wird die Waffe ausgeblendet
            gun.gameObject.SetActive(!(Aiming && Soldier.Weapon.Stats.AimFieldOfView < 30f));
        }

        void BuildViewModel()
        {
            var metal = new Color(0.14f, 0.14f, 0.16f);
            var wood = new Color(0.40f, 0.28f, 0.16f);
            var olive = new Color(0.3f, 0.34f, 0.2f);
            void Part(Vector3 p, Vector3 s, Color c) => Build.Box("Teil", gun, p, s, c, false);

            if (Soldier.Slot == 1)
            {
                Part(new Vector3(0, 0, 0.05f), new Vector3(0.05f, 0.07f, 0.22f), metal);
                Part(new Vector3(0, -0.08f, -0.02f), new Vector3(0.045f, 0.12f, 0.06f), wood);
                return;
            }
            if (Soldier.Slot >= 2)
            {
                switch (Soldier.Slot == 2 ? Soldier.Kit.GadgetA : Soldier.Kit.GadgetB)
                {
                    case GadgetKind.Raketenwerfer: Part(Vector3.zero, new Vector3(0.14f, 0.14f, 0.9f), olive); break;
                    case GadgetKind.Sanitaetsbeutel: Part(Vector3.zero, new Vector3(0.24f, 0.14f, 0.16f), Color.white); break;
                    case GadgetKind.Defibrillator:
                        Part(new Vector3(-0.09f, 0, 0), new Vector3(0.08f, 0.05f, 0.14f), Color.yellow);
                        Part(new Vector3(0.09f, 0, 0), new Vector3(0.08f, 0.05f, 0.14f), Color.yellow);
                        break;
                    case GadgetKind.Reparaturgeraet:
                        Part(Vector3.zero, new Vector3(0.1f, 0.12f, 0.3f), Color.yellow);
                        Part(new Vector3(0, 0.02f, 0.22f), new Vector3(0.03f, 0.03f, 0.18f), metal);
                        break;
                    default: Part(Vector3.zero, new Vector3(0.2f, 0.14f, 0.18f), olive); break;
                }
                return;
            }
            var kind = Soldier.Kit.Kind;
            float barrel = kind == ClassKind.Aufklaerer ? 0.6f : kind == ClassKind.Pionier ? 0.16f : 0.3f;
            Part(Vector3.zero, new Vector3(0.07f, 0.10f, 0.40f), metal);
            Part(new Vector3(0, 0.02f, 0.2f + barrel * 0.5f), new Vector3(0.03f, 0.03f, barrel), metal);
            Part(new Vector3(0, -0.11f, 0.05f), kind == ClassKind.Versorger ? new Vector3(0.14f, 0.13f, 0.14f) : new Vector3(0.05f, 0.16f, 0.08f), metal);
            Part(new Vector3(0, -0.02f, -0.28f), new Vector3(0.06f, 0.09f, 0.18f), wood);
            if (kind == ClassKind.Aufklaerer) Part(new Vector3(0, 0.09f, 0), new Vector3(0.05f, 0.05f, 0.22f), metal);
            else Part(new Vector3(0, 0.075f, -0.05f), new Vector3(0.012f, 0.05f, 0.012f), metal);
        }

        void Drive(float dt)
        {
            var vehicle = Soldier.Vehicle;
            wasInVehicle = true;
            Aiming = Input.GetMouseButton(1);
            orbitYaw += Input.GetAxisRaw("Mouse X") * Sensitivity * (Aiming ? 0.4f : 1f);
            orbitPitch = Mathf.Clamp(orbitPitch - Input.GetAxisRaw("Mouse Y") * Sensitivity * (Aiming ? 0.4f : 1f), -15f, 40f);

            vehicle.Throttle = (Input.GetKey(KeyCode.W) ? 1 : 0) - (Input.GetKey(KeyCode.S) ? 1 : 0);
            vehicle.Steer = (Input.GetKey(KeyCode.D) ? 1 : 0) - (Input.GetKey(KeyCode.A) ? 1 : 0);

            var rotation = Quaternion.Euler(orbitPitch, orbitYaw, 0);
            var pivot = vehicle.transform.position + Vector3.up * 3.6f;
            View.transform.SetPositionAndRotation(pivot - rotation * Vector3.forward * (Aiming ? 3f : 10f), rotation);
            View.fieldOfView = Mathf.MoveTowards(View.fieldOfView, Aiming ? 35f : 70f, 200f * dt);
            vehicle.AimPoint = Combat.Trace(Soldier, pivot, View.transform.forward, 300f, out var hit)
                ? hit.point : pivot + View.transform.forward * 300f;

            if (Input.GetMouseButton(0) && vehicle.Fire()) recoil = 0f;
            if (Input.GetKeyDown(KeyCode.E)) vehicle.Exit();
        }
    }
}
