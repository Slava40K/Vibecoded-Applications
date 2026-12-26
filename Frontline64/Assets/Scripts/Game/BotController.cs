using System.Collections.Generic;
using UnityEngine;
using UnityEngine.AI;
using Frontline64.Core;

namespace Frontline64.Game
{
    /// <summary>Bot: folgt dem Truppziel, bekämpft Gegner, nutzt die Gadgets seiner Klasse und fährt Fahrzeuge.</summary>
    [RequireComponent(typeof(Soldier))]
    public sealed class BotController : MonoBehaviour
    {
        const float ViewHalfAngle = 75f;

        public Soldier Soldier;
        NavMeshAgent agent;
        Soldier target, patient;
        Vehicle wanted;
        Vector3 goal;
        float thinkIn, reactIn, burstLeft, pauseLeft, strafeIn, lostFor, repathIn, supportIn, detonateIn;

        // Fahren
        List<Vector3> route;
        int waypoint, stuckCount;
        float holdFor, stuckFor, reverseFor;
        Vector3 lastPosition;
        Soldier gunTarget;

        static readonly List<(float, Soldier)> candidates = new List<(float, Soldier)>();

        public void Init(Soldier soldier)
        {
            Soldier = soldier;
            agent = gameObject.AddComponent<NavMeshAgent>();
            agent.enabled = false;
            agent.radius = 0.4f;
            agent.height = 1.8f;
            agent.acceleration = 30f;
            agent.angularSpeed = 540f;
            agent.stoppingDistance = 0.8f;
            agent.obstacleAvoidanceType = ObstacleAvoidanceType.LowQualityObstacleAvoidance;
        }

        public void Spawned(Vector3 position)
        {
            agent.enabled = false;
            Soldier.Spawn(position);
            agent.enabled = true;
            agent.Warp(position);
            target = patient = gunTarget = null;
            route = null;
            goal = position;
            thinkIn = Random.Range(0f, 0.35f);
            pauseLeft = burstLeft = strafeIn = repathIn = detonateIn = 0f;
            supportIn = Random.Range(1f, 4f);

            wanted = null;
            if (Random.value < 0.6f)
                foreach (var vehicle in Match.Instance.Vehicles)
                    if (!vehicle.Destroyed && !vehicle.Occupied && vehicle.HomeTeam == Soldier.Team
                        && Vector3.Distance(vehicle.transform.position, position) < 35f) { wanted = vehicle; break; }
        }

        public void Downed()
        {
            agent.enabled = false;
            target = patient = null;
        }

        void Update()
        {
            if (!Soldier.Alive) return;
            float dt = Time.deltaTime;
            if (dt <= 0f) return;
            if (Soldier.Vehicle != null) { Drive(dt); return; }
            if (!agent.enabled)
            {
                agent.enabled = true;
                agent.Warp(transform.position);
            }
            if (!agent.isOnNavMesh)
            {
                // Nach dem Aussteigen kann man neben dem Netz stehen
                if (NavMesh.SamplePosition(transform.position, out var near, 8f, NavMesh.AllAreas)) agent.Warp(near.position);
                return;
            }

            thinkIn -= dt;
            if (thinkIn <= 0f) { thinkIn = 0.35f; Think(); }
            repathIn -= dt;
            if (detonateIn > 0f && (detonateIn -= dt) <= 0f) Gadgets.Detonate(Soldier);

            if (target != null && target.Alive) Fight(dt);
            else Travel();
        }

        float SightRange => Soldier.Kit.Kind == ClassKind.Aufklaerer ? 130f : 75f;

        bool CanHarm(Soldier other) =>
            other.Vehicle == null || other.Vehicle.Stats.BulletFactor > 0f
            || (Soldier.Vehicle != null ? Soldier.Vehicle.Stats.Cannon : Soldier.Kit.Kind == ClassKind.Pionier && Soldier.Rockets > 0);

        Soldier FindEnemy(float range, bool allAround, float facing)
        {
            candidates.Clear();
            var forward = Quaternion.Euler(0, facing, 0) * Vector3.forward;
            foreach (var other in Match.Instance.Soldiers)
            {
                if (other.Team == Soldier.Team || !other.Alive || !CanHarm(other)) continue;
                var delta = other.transform.position - transform.position;
                float distance = delta.magnitude;
                if (distance > range) continue;
                if (!allAround && distance > 8f && !other.Spotted && Vector3.Angle(forward, delta) > ViewHalfAngle) continue;
                candidates.Add((distance, other));
            }
            candidates.Sort((a, b) => a.Item1.CompareTo(b.Item1));
            // Sichtprüfung nur für die nächsten drei, das hält 64 Bots günstig
            for (int i = 0; i < candidates.Count && i < 3; i++)
                if (Combat.CanSee(Soldier, candidates[i].Item2)) return candidates[i].Item2;
            return null;
        }

        void Think()
        {
            bool alarmed = Time.time - Soldier.LastHitTime < 2f;
            if (target != null && target.Alive && CanHarm(target) && Combat.CanSee(Soldier, target))
            {
                lostFor = 0f;
                target.SpottedUntil = Mathf.Max(target.SpottedUntil, Time.time + Soldier.Kit.SpotSeconds * 0.3f);
            }
            else
            {
                if (target != null)
                {
                    lostFor += 0.35f;
                    if (target.Alive && lostFor < 1f) return;
                    if (target.Alive) { goal = target.transform.position; SetGoal(goal); }
                    target = null;
                }
                var found = FindEnemy(SightRange, alarmed, transform.eulerAngles.y);
                if (found != null)
                {
                    target = found;
                    lostFor = 0f;
                    reactIn = Random.Range(0.35f, 0.75f);
                }
                else if (alarmed)
                {
                    var towards = Soldier.LastHitFrom - transform.position;
                    towards.y = 0;
                    if (towards.sqrMagnitude > 0.1f) transform.rotation = Quaternion.LookRotation(towards);
                }
            }
            supportIn -= 0.35f;
            Support();
        }

        /// <summary>Klassenaufgaben: heilen, wiederbeleben, versorgen, reparieren, aufklären.</summary>
        void Support()
        {
            bool busy = target != null;
            var forward = transform.forward;
            switch (Soldier.Kit.Kind)
            {
                case ClassKind.Sturm:
                    patient = busy ? null : Gadgets.DownedAlly(Soldier, 22f);
                    if (patient != null) Gadgets.Use(Soldier, GadgetKind.Defibrillator, Soldier.Eye, forward, 0f, true);
                    if (supportIn <= 0f && Soldier.Health.Current < 60f) Drop(GadgetKind.Sanitaetsbeutel);
                    break;
                case ClassKind.Versorger:
                    if (supportIn <= 0f && AllyNeedsAmmo()) Drop(GadgetKind.Munitionskiste);
                    if (target != null && target.Vehicle != null && Soldier.Charges > 0
                        && Vector3.Distance(transform.position, target.transform.position) < 5f && detonateIn <= 0f)
                    {
                        Gadgets.Use(Soldier, GadgetKind.Sprengladung, Soldier.Eye, forward, 0f, true);
                        detonateIn = 1.5f;
                    }
                    break;
                case ClassKind.Pionier:
                    if (busy) break;
                    foreach (var vehicle in Match.Instance.Vehicles)
                    {
                        if (vehicle.Destroyed || vehicle.Team != Soldier.Team || vehicle.Health > vehicle.Stats.MaxHealth * 0.7f) continue;
                        if (Vector3.Distance(transform.position, vehicle.transform.position) > 18f) continue;
                        if (!Gadgets.Use(Soldier, GadgetKind.Reparaturgeraet, Soldier.Eye, forward, 0.35f, true))
                            SetGoal(vehicle.transform.position);
                        break;
                    }
                    break;
                default:
                    if (supportIn > 0f) break;
                    var order = Match.Instance.Order(Soldier);
                    if (Vector3.Distance(transform.position, order) < 45f)
                        Drop(Random.value < 0.5f ? GadgetKind.Einstiegsfunk : GadgetKind.Bewegungssensor);
                    break;
            }
        }

        void Drop(GadgetKind kind)
        {
            if (Gadgets.Use(Soldier, kind, Soldier.Eye, transform.forward, 0f, true)) supportIn = 20f;
        }

        bool AllyNeedsAmmo()
        {
            foreach (var other in Match.Instance.Soldiers)
                if (other.Team == Soldier.Team && other.OnFoot && other.Primary.Reserve < other.Primary.Stats.ReserveAmmo / 2
                    && Vector3.Distance(transform.position, other.transform.position) < 6f) return true;
            return false;
        }

        void SetGoal(Vector3 position)
        {
            if (NavMesh.SamplePosition(position, out var hit, 8f, NavMesh.AllAreas)) agent.SetDestination(hit.position);
        }

        void Face(Vector3 position, float dt)
        {
            var flat = position - transform.position;
            flat.y = 0;
            if (flat.sqrMagnitude > 0.01f)
                transform.rotation = Quaternion.RotateTowards(transform.rotation, Quaternion.LookRotation(flat), 360f * dt);
        }

        void Fight(float dt)
        {
            agent.updateRotation = false;
            agent.speed = 3.4f;
            Face(target.transform.position, dt);

            float distance = Vector3.Distance(transform.position, target.transform.position);
            strafeIn -= dt;
            if (strafeIn <= 0f)
            {
                strafeIn = Random.Range(0.8f, 1.8f);
                var step = transform.right * Random.Range(-3f, 3f);
                // Weit entfernte Gegner: dabei vorrücken, außer als Aufklärer
                if (distance > 45f && Soldier.Kit.Kind != ClassKind.Aufklaerer) step += transform.forward * 5f;
                agent.SetDestination(transform.position + step);
            }

            reactIn -= dt;
            var flat = target.transform.position - transform.position;
            flat.y = 0;
            if (reactIn > 0f || lostFor > 0f || Vector3.Angle(transform.forward, flat) > 12f) return;

            if (target.Vehicle != null && Soldier.Kit.Kind == ClassKind.Pionier && Soldier.Rockets > 0)
            {
                Soldier.Select(2);
                var rocketAim = (target.Vehicle.Center - Soldier.Eye).normalized;
                Gadgets.Use(Soldier, GadgetKind.Raketenwerfer, Soldier.Eye, Combat.Spread(rocketAim, 1.5f), dt, true);
                return;
            }
            if (distance > 12f && distance < 28f && Random.value < 0.08f * dt)
                Gadgets.ThrowGrenade(Soldier, Soldier.Eye, (target.transform.position - Soldier.Eye).normalized);

            Soldier.Select(Soldier.Primary.InMagazine == 0 && Soldier.Primary.Reserve == 0 ? 1 : 0);
            var weapon = Soldier.Weapon;
            if (weapon.InMagazine == 0) { weapon.StartReload(); return; }
            if (pauseLeft > 0f) { pauseLeft -= dt; return; }
            if (burstLeft <= 0f) burstLeft = Random.Range(0.2f, 0.5f);
            burstLeft -= dt;
            if (burstLeft <= 0f) pauseLeft = Random.Range(0.35f, 0.8f);
            if (!weapon.TryFire()) return;

            var muzzle = Soldier.Eye - Vector3.up * 0.25f;
            var goalPoint = target.Vehicle != null ? target.Vehicle.Center : target.Chest;
            var aim = (goalPoint - Soldier.Eye).normalized;
            var direction = Combat.Spread(aim, Soldier.Kit.Kind == ClassKind.Aufklaerer ? 1.2f : 2.5f);
            // Bots treffen etwas schwächer als der Spieler, sonst wirkt das Gefecht unfair
            var end = Combat.Fire(Soldier, weapon.Stats, Soldier.Eye, direction, 0.7f);
            Effects.Tracer(muzzle + transform.forward * 0.8f, end);
            Effects.PlayAt(Effects.Shot, muzzle, 0.6f);
        }

        void Travel()
        {
            agent.updateRotation = true;
            agent.speed = 5.6f;
            Soldier.Select(0);
            if (Soldier.Primary.InMagazine < Soldier.Primary.Stats.MagazineSize / 3) Soldier.Primary.StartReload();

            if (patient != null && patient.Downed) { if (repathIn <= 0f) { repathIn = 0.5f; SetGoal(patient.transform.position); } return; }
            if (wanted != null)
            {
                if (wanted.Destroyed || wanted.Occupied) wanted = null;
                else if (wanted.CanEnter(Soldier)) { Board(wanted); return; }
                else { if (repathIn <= 0f) { repathIn = 1f; SetGoal(wanted.transform.position); } return; }
            }

            if (repathIn > 0f) return;
            repathIn = Random.Range(0.8f, 1.4f);
            var order = Match.Instance.Order(Soldier);
            bool arrived = !agent.pathPending && (!agent.hasPath || agent.remainingDistance < 1.5f);
            if (arrived || Vector3.Distance(order, goal) > 16f)
            {
                var offset = Random.insideUnitCircle * 9f;
                goal = order + new Vector3(offset.x, 0, offset.y);
                SetGoal(goal);
            }
        }

        void Board(Vehicle vehicle)
        {
            wanted = null;
            agent.enabled = false;
            vehicle.Enter(Soldier);
            route = null;
            holdFor = stuckFor = reverseFor = 0f;
            stuckCount = 0;
            lastPosition = vehicle.transform.position;
        }

        void Drive(float dt)
        {
            var vehicle = Soldier.Vehicle;
            var map = Match.Instance.Map;
            var position = vehicle.transform.position;

            thinkIn -= dt;
            if (thinkIn <= 0f)
            {
                thinkIn = 0.4f;
                gunTarget = FindEnemy(vehicle.Stats.Cannon ? 110f : 80f, true, vehicle.transform.eulerAngles.y);
            }
            if (gunTarget != null && gunTarget.Alive)
            {
                var point = gunTarget.Vehicle != null ? gunTarget.Vehicle.Center : gunTarget.Chest - Vector3.up * (vehicle.Stats.Cannon ? 0.8f : 0f);
                vehicle.AimPoint = point;
                reactIn -= dt;
                if (reactIn <= 0f && vehicle.OnTarget && vehicle.Fire() && vehicle.Stats.Cannon) reactIn = Random.Range(0.3f, 1.2f);
            }
            else
            {
                vehicle.AimPoint = position + vehicle.transform.forward * 40f + Vector3.up * 1.5f;
                reactIn = 0.8f;
            }

            var order = Match.Instance.Order(Soldier);
            if (route == null)
            {
                route = map.Route(position, order);
                waypoint = 0;
                goal = order;
            }
            vehicle.Throttle = vehicle.Steer = 0f;

            if (waypoint >= route.Count)
            {
                if (!vehicle.Stats.Cannon) { vehicle.Exit(); return; }
                holdFor += dt;
                if (holdFor > 20f && Vector3.Distance(order, goal) > 16f) { route = null; holdFor = 0f; }
                return;
            }

            var delta = route[waypoint] - position;
            delta.y = 0;
            if (delta.magnitude < 6f) { waypoint++; return; }
            float angle = Vector3.SignedAngle(vehicle.transform.forward, delta, Vector3.up);
            if (reverseFor > 0f)
            {
                reverseFor -= dt;
                vehicle.Throttle = -0.5f;
                vehicle.Steer = angle > 0 ? -1f : 1f;
                return;
            }
            vehicle.Steer = Mathf.Clamp(angle / 25f, -1f, 1f);
            vehicle.Throttle = Mathf.Abs(angle) > 60f ? 0.25f : gunTarget != null && vehicle.Stats.Cannon ? 0.2f : 1f;

            stuckFor += dt;
            if (stuckFor < 3f) return;
            stuckFor = 0f;
            if (Vector3.Distance(position, lastPosition) < 1.5f)
            {
                reverseFor = 1.5f;
                if (++stuckCount >= 4) { vehicle.Exit(); return; }
            }
            lastPosition = position;
        }
    }
}
