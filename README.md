# lfm3-8b-actions

Inférence IA **100 % gratuite et sans GPU** sur les runners publics GitHub Actions :
**Liquid AI LFM2.5-8B-A1B** (8,3B paramètres au total, ~1,5B actifs) quantifié en **Q4_K_M** via **llama.cpp**.

- Dépôt **public** → minutes Actions illimitées (job plafonné à 6 h).
- Runner `ubuntu-latest` : 4 vCPU, 16 Go RAM, ~10–11 Go de disque libre.
- Modèle : ~4,8 Go (GGUF Q4_K_M), mis en cache avec `actions/cache` (10 Go gratuits) →
  **première exécution ~10–15 min** (compilation + téléchargement), **suivantes ~2–5 min**.
- Sampling recommandé Liquid AI : `temp 0.2 · top_k 80 · repeat_penalty 1.05`.
- Le modèle est **reasoning** : la réponse contient une chaîne de pensée puis la réponse finale.

## Utilisation

**Actions → « Inference IA LFM2.5-8B-A1B (CPU gratuit) » → Run workflow**

🔗 Lien direct : https://github.com/teteekoue/lfm3-8b-actions/actions/workflows/lfm25-inference.yml

### Mode `smoke` (défaut) — test rapide
Prompt libre → la réponse est affichée dans les logs du job (et dans le résumé de l'étape).

### Mode `serveur` — l'IA accessible depuis ton ordinateur
1. `llama-server` démarre sur le runner (API **compatible OpenAI**, `/v1/chat/completions`).
2. `cloudflared` ouvre un **Cloudflare Quick Tunnel** : `https://<nom-aleatoire>.trycloudflare.com`.
3. L'URL publique apparaît dans les logs et dans le **résumé de l'étape** ; le job reste en ligne
   pendant `duree_minutes` (défaut 45, max 330) en surveillant les deux processus.
4. Depuis ton PC :

```bash
curl https://<url>.trycloudflare.com/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"LFM2.5-8B-A1B-Q4_K_M",
       "messages":[{"role":"user","content":"Bonjour ! Présente-toi."}],
       "max_tokens":2048, "temperature":0.2, "top_k":80, "stream":false}'
```

> ⚠️ **Le modèle est reasoning : budget `max_tokens` généreux (≥ 1024–2048).** Les premiers
> tokens partent en chaîne de pensée (`reasoning_content`) ; avec `max_tokens` trop petit,
> `choices[0].message.content` reste vide et `finish_reason` vaut `"length"`.
> Côté client OpenAI SDK : lis aussi `choices[0].message.reasoning_content` (extension
> non-standard) et passe `top_k` via `extra_body={"top_k": 80}`. En streaming, affiche un
> indicateur « réflexion… » tant que `delta.reasoning_content` arrive, puis `delta.content`.
> Mesuré sur cette infra (run 51954158611) : ~23,3 tok/s decode, ~33–44 tok/s prefill (petits prompts).
>
> ⚠️ Le Quick Tunnel est **éphémère et public** : quiconque possède l'URL peut appeler le modèle
> jusqu'à la fin du job. Définis le secret **`LLAMA_API_KEY`** (Settings → Secrets → Actions)
> pour exiger un `Authorization: Bearer <clé>`.

## Secrets optionnels

| Secret | Rôle |
| --- | --- |
| `LLAMA_API_KEY` | Protège l'API en mode serveur (`Authorization: Bearer`) |
| `HF_TOKEN` | Jeton Hugging Face, uniquement si le dépôt du modèle devient restreint |

## Performances attendues (4 vCPU)

| Étape | Débit |
| --- | --- |
| Prefill (lecture du prompt) | 60–110 tok/s |
| Decode, contexte < 8k | 18–25 tok/s |
| Decode, contexte 32k | 12–18 tok/s |
| Decode, contexte 64k–128k | 8–14 tok/s |

Le contexte est réglable via l'entrée `contexte` (8192 / 16384 / 32768 / 65536 / **131072**, défaut **131 072 — le maximum du modèle**), avec KV cache quantifié `q8_0` (~1,6 Go à 128k).

### Benchmarks intégrés

En mode `serveur`, après l'ouverture du tunnel, une étape **« Benchmark d'inference (vitesses) »**
mesure prefill (`prompt_per_second`) et decode (`predicted_per_second`) via l'API locale
(champ `timings` de llama-server) sur 3 prompts : question courte, prefill lourd (~3 000 tokens) et explication créative. Les résultats s'affichent dans les logs et le résumé du job.

### Déploiement automatique par push

Un push sur la branche de travail avec le marqueur `[deploy-serveur]` dans le message du commit
déclenche directement le mode serveur (contexte max, tunnel ~5 h 20). Un push sans marqueur
relance un simple smoke test. Le dispatch manuel reste disponible via **Run workflow**.

## Limites

- Pas idéal pour générer/déboguer du code lourd ni pour la culture générale sans
  contexte : préfère le **RAG** (fournir les fichiers du dépôt dans le prompt).
- Le tunnel Quick est une **démo**, pas un service de production (URL publique, adaptée
  à une session de test).
- KV cache FP16 divisé par ~2 grâce à `--cache-type-k/v q8_0` sans perte mesurable.

## Licence du modèle

LFM Open License v1.0 — libre pour la recherche/usage non commercial, et commercial
sous 10 M$ de CA annuel. Au-delà : licence commerciale Liquid AI. Voir `LICENSE` côté
[huggingface.co/LiquidAI/LFM2.5-8B-A1B-GGUF](https://huggingface.co/LiquidAI/LFM2.5-8B-A1B-GGUF).

## Structure

```
.github/workflows/lfm25-inference.yml   # le workflow (modes smoke / serveur)
```
