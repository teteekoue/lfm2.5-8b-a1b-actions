# CONTEXT.md — Mémoire de projet (lfm2.5-8b-a1b-actions)

> À lire EN PREMIER. État au 26/12/2026 : dépôt renommé selon le nom complet du modèle ;
> les PR initiales sont fusionnées dans `main`.

## Ce que c'est
Exécuter **Huihui LFM2.5-8B-A1B Abliterated i1 Q4_K_M** sur les runners CPU publics
GitHub Actions, servi par **llama.cpp `llama-server`** avec un contexte fixe de **131072**,
exposé :
1. ponctuellement (mode `smoke`) dans les logs/résumés du job ;
2. via **Cloudflare Quick Tunnel** (mode `serveur`) : API OpenAI-compatible éphémère
   (`https://<random>.trycloudflare.com`), pour intégrer depuis n'importe quel poste/appli.

## Runs de référence
| Run | Contenu | Résultat |
|---|---|---|
| [#51950881821](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51950881821) | 1re tentative (llama-cli) | ❌ échec silencieux → pivot vers llama-server local |
| [#51951612270](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51951612270) | smoke via llama-server+curl | ✅ |
| [#51952319102](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51952319102) | échec sur cache corrompu | ❌ → fixes anti-corruption + clé `v2` |
| [#51952511931](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51952511931) | cache v2 sain | ✅ + « Post Cache » OK |
| [#51954158611](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51954158611) | **déploiement serveur 128k** | serveur et benchmark démarrés ; keepalive encore actif à 14:45 UTC |

Mesures client précédentes (depuis le PC du propriétaire) : `/health` → ok ; decode
**~23,3 tok/s** ; prefill 33–44 tok/s (petits prompts). Le benchmark serveur mesure désormais
aussi la latence HTTP totale ; les valeurs détaillées sont publiées dans le résumé du run.

## Décisions & pourquoi
1. **LFM2.5-8B-A1B** : seul « grand » modèle exploitable sur 4 vCPU
   (architecture hybride conv+6 GQA, KV ~24 Kio/token FP16). « LFM3 » n'existe qu'en ≤ ~2B.
2. **Q4_K_M** (~4,8 Go) : tient dans 14 Go disque + plafond 10 Go d'`actions/cache`.
   Licence : **LFM Open License v1.0** (libre ≤ 10 M$ CA/an).
3. **KV cache `q8_0`** : ~1,6 Go @ 131072 tokens (vs ~3,1 Go FP16) — demandé explicitement
   par le propriétaire : « contexte maximum (son max), pas 16k ».
4. **llama.cpp, pas PyTorch** : binaire < 50 Mo, AVX2, zéro dépendance Python.
5. **Quick Tunnel** (`cloudflared tunnel --url`) : pas de compte Cloudflare ;
   URL aléatoire ; durée de vie = job, arrêt prévu cinq heures après son démarrage
   (le job a une limite de sécurité de six heures). Usage : démo/dev **éphémère**.
6. **Déploiement par push `[deploy-serveur]`** : le jeton GitHub App du sandbox renvoie
   **403 sur `workflow_dispatch`** (« Resource not accessible by integration »).
   Le push reste autorisé ⇒ marqueur dans le message du commit pour forcer
   `mode=serveur`, `contexte=131072`. Le humain peut dispatcher par le bouton.
7. **Sampling Liquid AI** : temp 0.2 / top_k 80 / repeat_penalty 1.05 — ne pas modifier
   sans mesure chiffrée.
8. **Récupération de l'URL éphémère** : publier un statut de déploiement GitHub `llama-api`
   pendant le serveur ; `scripts/current-api-url.sh` interroge l'API GitHub et ne persiste
   pas le tunnel dans le dépôt.
9. **Modèle unique** : le GGUF communautaire Huihui ablitéré i1 Q4_K_M (~5,16 Go), avec
   contexte llama.cpp fixé à 131072 tokens (128k natifs du modèle) et cache K/V q8_0.
   Son comportement n'a pas été évalué indépendamment ici. Le mode serveur exige
   `LLAMA_API_KEY`, stockée uniquement dans les secrets GitHub Actions (pas dans le dépôt).

## Pièges rencontrés (ne pas retomber dedans)
- **Échec silencieux llama-cli** (stderr non capturé, TTY requis) → tout passe par
  llama-server + `/v1/chat/completions` local, avec `tail` des logs en `if: failure()`.
- **Cache 4,85 Go corrompu / restauration partielle** → `save-always: true` +
  auto-réparation dans le step de vérif (re-téléchargement si taille < 4 Go) + clé `v2`.
- **`Illegal instruction` au démarrage depuis un binaire caché** → les capacités CPU varient
  entre runners ; compiler llama.cpp avec `GGML_NATIVE=OFF` et isoler le nouveau cache (`v3`).
- **`content: ""` / `finish_reason: "length"`** : modèle **reasoning** — la CoT
  arrive en `reasoning_content` AVANT. Budget `max_tokens` ≥ 1024–2048 ;
  côté SDK : `reasoning_content` à lire explicitement, `top_k` via `extra_body`.
- **Éditions parallèles d'un même fichier** dans un seul batch : la 2ᵉ écrase la 1ʳᵉ.
  Toujours éditer un même fichier séquentiellement.
- **`gh run view --log` inutilisable** depuis le sandbox (hôte
  `results-receiver.actions.githubusercontent.com` hors allowlist) → piloter via les
  **conclusions d'étapes** (`gh run view <id> --json jobs`) et garder les scripts simples.
- **`gh pr edit` + `&&` enchaîné** : un échec GraphQL (dépréciation Projects classic)
  fait échouer toute la chaîne → chaîner les ops autonomes séparément.
- Le trigger `push` vise `main` et les pull requests testent les changements du workflow.

## Non-objectifs / limites assumées
- Pas d'instance permanente possible : tout déploiement est ≤ 6 h, URL jetable.
- Pas de GPU, pas de self-hosted, pas de services payants.
- Pas de code lourd généré par le modèle (faible à 1,5B actifs) : privilégier le RAG
  (fournir les fichiers du dépôt dans le prompt).

## Pistes / à faire
- Mesurer et publier les latences et débits sur plusieurs runs, notamment à 64k–128k de contexte.
- Ajouter la cible `llama-bench` (build + étape bench officielle).
- Grammaires **GBNF** pour sortie JSON stricte (classification d'issues/PR).
- Basculer sur `ubuntu-24.04-arm` si le débit devient critique (+15–25 % annoncé).
- Intégration « copilote dépôt » : workflow_dispatch qui lit un diff et commente la PR
  (attention : un tel job doit poster via `GITHUB_TOKEN` limité, jamais en clair).

## Liens utiles
- GGUF utilisé : https://huggingface.co/mradermacher/Huihui-LFM2.5-8B-A1B-abliterated-i1-GGUF
- Docs Liquid AI : https://docs.liquid.ai (recommandations de sampling, reasoning)
- Workflow : `.github/workflows/lfm25-inference.yml`
- PRs : [#1](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/pull/1) workflow ·
  [#2](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/pull/2) contexte max + deploy push ·
  [#3](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/pull/3) docs reasoning ·
  [#4](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/pull/4) README + CONTEXT + AGENTS
