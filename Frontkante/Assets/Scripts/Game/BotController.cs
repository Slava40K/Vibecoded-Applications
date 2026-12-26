using UnityEngine;
using UnityEngine.AI;

namespace Frontkante.Game
{
    /// <summary>Einfacher Bot: läuft Punkte auf der Karte an, sieht Gegner, reagiert verzögert und schießt in Salven.</summary>
    [RequireComponent(typeof(Soldier))]
    public sealed class BotController : MonoBehaviour
    {
        const float SightRange = 70f, ViewHalfAngle = 70f;

        public Soldier Soldier;
        NavMeshAgent agent;
        Soldier target;
        float thinkIn, reactIn, burstLeft, pauseLeft, strafeIn, lostFor;

        public void Init(Soldier soldier)
        {
            Soldier = soldier;
            agent = gameObject.AddComponent<NavMeshAgent>();
            agent.radius = 0.4f;
            agent.height = 1.8f;
            agent.speed = 4.4f;
            agent.acceleration = 30f;
            agent.angularSpeed = 540f;
            agent.stoppingDistance = 0.8f;
        }

        public void Spawned(Vector3 position)
        {
            agent.enabled = false;
            Soldier.Spawn(position);
            agent.enabled = true;
            agent.Warp(position);
            target = null;
            thinkIn = Random.Range(0f, 0.2f);
            pauseLeft = burstLeft = strafeIn = 0f;
        }

        void Update()
        {
            if (!Soldier.Alive || !agent.isOnNavMesh) return;
            float dt = Time.deltaTime;
            Soldier.Weapon.Tick(dt);
            thinkIn -= dt;
            if (thinkIn <= 0f) { thinkIn = 0.2f; Think(); }

            if (target != null && target.Alive) Fight(dt);
            else Travel();
        }

        void Think()
        {
            if (target != null && target.Alive && Combat.CanSee(Soldier, target)) { lostFor = 0f; return; }
            if (target != null)
            {
                lostFor += 0.2f;
                if (target.Alive && lostFor < 1f) return;
                if (target.Alive) agent.SetDestination(target.transform.position);
                target = null;
            }

            Soldier best = null;
            float bestDistance = SightRange;
            bool alarmed = Time.time - Soldier.LastHitTime < 2f;
            foreach (var other in Match.Instance.Soldiers)
            {
                if (other.Team == Soldier.Team || !other.Alive) continue;
                var delta = other.transform.position - transform.position;
                if (delta.magnitude >= bestDistance) continue;
                if (!alarmed && delta.magnitude > 6f && Vector3.Angle(transform.forward, delta) > ViewHalfAngle) continue;
                if (!Combat.CanSee(Soldier, other)) continue;
                best = other;
                bestDistance = delta.magnitude;
            }
            if (best != null)
            {
                target = best;
                lostFor = 0f;
                reactIn = Random.Range(0.3f, 0.65f);
            }
            else if (alarmed)
            {
                var towards = Soldier.LastHitFrom - transform.position;
                towards.y = 0;
                if (towards.sqrMagnitude > 0.1f) transform.rotation = Quaternion.LookRotation(towards);
            }
        }

        void Fight(float dt)
        {
            agent.updateRotation = false;
            var flat = target.transform.position - transform.position;
            flat.y = 0;
            if (flat.sqrMagnitude > 0.01f)
                transform.rotation = Quaternion.RotateTowards(transform.rotation, Quaternion.LookRotation(flat), 360f * dt);

            strafeIn -= dt;
            if (strafeIn <= 0f)
            {
                strafeIn = Random.Range(0.7f, 1.6f);
                var side = transform.right * Random.Range(-3f, 3f);
                agent.SetDestination(transform.position + side);
            }

            reactIn -= dt;
            if (reactIn > 0f || lostFor > 0f || Vector3.Angle(transform.forward, flat) > 12f) return;

            var weapon = Soldier.Weapon;
            if (weapon.InMagazine == 0) { weapon.StartReload(); return; }
            if (pauseLeft > 0f) { pauseLeft -= dt; return; }
            if (burstLeft <= 0f) burstLeft = Random.Range(0.2f, 0.5f);
            burstLeft -= dt;
            if (burstLeft <= 0f) pauseLeft = Random.Range(0.35f, 0.8f);
            if (!weapon.TryFire()) return;

            var muzzle = Soldier.Eye - Vector3.up * 0.25f;
            var aim = (target.Chest - Soldier.Eye).normalized;
            var direction = Combat.Spread(aim, 2.6f);
            // Bots treffen etwas schwächer als der Spieler, sonst wirkt das Gefecht unfair
            var end = Combat.Fire(Soldier, Soldier.Eye, direction, 0.7f);
            Effects.Tracer(muzzle + transform.forward * 0.8f, end);
            Effects.PlayAt(Effects.Shot, muzzle, 0.6f);
        }

        void Travel()
        {
            agent.updateRotation = true;
            if (Soldier.Weapon.InMagazine < Soldier.Weapon.Stats.MagazineSize / 3) Soldier.Weapon.StartReload();
            if (agent.pathPending || (agent.hasPath && agent.remainingDistance > 1.5f)) return;
            var objectives = Match.Instance.Map.Objectives;
            var goal = objectives[Random.Range(0, objectives.Count)];
            goal += new Vector3(Random.Range(-3f, 3f), 0, Random.Range(-3f, 3f));
            if (NavMesh.SamplePosition(goal, out var hit, 6f, NavMesh.AllAreas)) agent.SetDestination(hit.position);
        }
    }
}
