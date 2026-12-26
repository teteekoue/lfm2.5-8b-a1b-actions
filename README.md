# lfm2.5-8b-a1b-actions

> Inférence **100 % gratuite et sans GPU** d'un LLM sur les runners publics
> GitHub Actions — **Liquid AI LFM2.5-8B-A1B** via llama.cpp, exposé partout :
> logs de CI, ou API OpenAI-compatible éphémère via **Cloudflare Quick Tunnel**.

## Pourquoi ce projet

GitHub Actions exécute n'importe quel workflow gratuitement sur un dépôt **public**
(minutes illimitées, job ≤ 6 h, 4 vCPU / 16 Go RAM / ~10 Go disque libre). Un modèle
MoE à ~1,5B paramètres actifs par token (~4,8 Go en Q4_K_M) y tourne confortablement,
contexte maximal inclus.

```
Ton PC / ton appli
      │  HTTPS (Bearer optionnel via LLAMA_API_KEY)
      ▼
Cloudflare Quick Tunnel  (https://<random>.trycloudflare.com — éphémère)
      │
      ▼
Runner ubuntu-latest : llama-server (-t 4, contexte ≤ 131 072, KV cache q8_0)
      │
      ▼
LFM2.5-8B-A1B-Q4_K_M.gguf  (~4,8 Go — cache actions/cache « lfm25-8b-a1b-q4km-v2 »)
```

## Utilisation

**Actions → « Inference IA LFM2.5-8B-A1B (CPU gratuit) » → Run workflow**

🔗 Lien direct : https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/workflows/lfm25-inference.yml

### Mode `smoke` — test rapide (~2–5 min une fois le cache chaud)
Prompt libre → la réponse est affichée dans les logs du job (et le résumé de l'étape).

### Mode `serveur` — l'IA accessible depuis ton PC
1. `llama-server` démarre (API **compatible OpenAI** : `/v1/chat/completions`, `/v1/models`, `/health`).
2. `cloudflared` ouvre un **Cloudflare Quick Tunnel** → URL `trycloudflare.com` affichée
   dans les logs + résumé de l'étape.
3. Le job reste en ligne `duree_minutes` (défaut 45, max 330) en surveillant les deux processus.

Au lancement manuel, choisis `modele=standard` ou `modele=abliterated`. Le modèle standard
reste le défaut. La variante ablitérée utilise
[Huihui-LFM2.5-8B-A1B-abliterated i1 Q4_K_M](https://huggingface.co/mradermacher/Huihui-LFM2.5-8B-A1B-abliterated-i1-GGUF)
(~5,16 Go); son premier lancement télécharge et met en cache son propre fichier.
Cette variante communautaire est annoncée comme réduisant les refus de sécurité et n'est pas
évaluée indépendamment par ce dépôt. Pour l'exposer via le tunnel, configure obligatoirement
le secret `LLAMA_API_KEY`. Utilise comme champ `model` la valeur retournée par `/v1/models`.

Pour récupérer l'URL courante depuis un terminal authentifié avec `gh` :

```bash
bash scripts/current-api-url.sh
```

Le workflow publie l'URL comme statut temporaire dans GitHub Deployments ; elle n'est pas
enregistrée dans le dépôt. Le script ne renvoie une URL que pendant que le serveur est actif.

```bash
curl https://<url>.trycloudflare.com/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model":"LFM2.5-8B-A1B-Q4_K_M",
       "messages":[{"role":"user","content":"Bonjour ! Présente-toi."}],
       "max_tokens":2048, "temperature":0.2, "top_k":80, "stream":false}'
```

## Entrées du workflow

| Entrée | Défaut | Rôle |
|---|---|---|
| `mode` | `smoke` | `smoke` (réponse dans les logs) ou `serveur` (tunnel public) |
| `modele` | `standard` | `standard` ou variante communautaire `abliterated` |
| `prompt` | prompt sécurité GitHub | Prompt du mode smoke |
| `duree_minutes` | `45` | Durée de vie du mode serveur (≤ 330 min) |
| `contexte` | **`131072`** | 8192 / 16384 / 32768 / 65536 / 131072 (max du modèle) — KV cache `q8_0` (~1,6 Go à 128k) |

Secrets (Settings → Secrets and variables → Actions) :

| Secret | Rôle |
|---|---|
| `LLAMA_API_KEY` | Exige `Authorization: Bearer <clé>` sur l'API en mode serveur; obligatoire pour `modele=abliterated` |
| `HF_TOKEN` | Téléchargement du modèle si le dépôt Hugging Face devient restreint |

## Performances (4 vCPU)

| Étape | Attendu | **Mesuré** (run [#51954158611](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/runs/51954158611)) |
|---|---|---|
| Prefill (lecture du prompt) | 60–110 tok/s | ~33–44 tok/s sur petits prompts |
| Decode, contexte < 8k | 18–25 tok/s | **~23,3 tok/s** ✅ |
| Decode, contexte 64k–128k | 8–14 tok/s | à mesurer via le benchmark intégré |

### Benchmarks intégrés

En mode `serveur`, une étape **« Benchmark d'inference (vitesses) »** mesure la latence HTTP
totale et `prompt_per_second` / `predicted_per_second` via l'API locale (champ `timings`) sur
3 prompts (question courte, prefill lourd ~3 000 tokens, explication créative). Résultats dans
les logs et le résumé du job. Les changements du workflow sont aussi testés sur les pull requests.

## ⚠️ Le modèle est reasoning — l'erreur n°1 à éviter

LFM2.5-8B-A1B émet d'abord sa **chaîne de pensée** en `reasoning_content`, puis la réponse en
`content`. Avec un `max_tokens` trop faible, la CoT consomme tout le budget :
`content` vide + `finish_reason: "length"`.

**Règles** : `max_tokens` ≥ **1024–2048** ; lis aussi `choices[0].message.reasoning_content`
(extension non-standard) côté client ; `top_k` est hors-spec OpenAI
(`extra_body={"top_k": 80}` avec le SDK). En streaming, affiche un indicateur « réflexion… »
tant que `delta.reasoning_content` arrive, puis `delta.content`.

```python
from openai import OpenAI
client = OpenAI(base_url="https://<url>.trycloudflare.com/v1", api_key="au-choix")

r = client.chat.completions.create(
    model="LFM2.5-8B-A1B-Q4_K_M",
    messages=[{"role": "user", "content": "Ta question"}],
    max_tokens=2048, temperature=0.2, stream=True,
    extra_body={"top_k": 80},
)
for chunk in r:
    delta = chunk.choices[0].delta
    if getattr(delta, "reasoning_content", None):
        pass  # réflexion…
    elif delta.content:
        print(delta.content, end="", flush=True)
```

## Déploiement automatique par push

Un push sur `main` contenant `[deploy-serveur]` dans le message du commit
déclenche directement le mode serveur (contexte 131072,
tunnel ~5 h 20). Un push sans marqueur relance un simple smoke test.
Le dispatch manuel reste disponible via **Run workflow** ci-dessus.

## Limites

- Tunnel Quick = **démo**, pas un service de production (URL publique, durée de vie = job).
- Pas idéal pour du code lourd ni la culture générale sans contexte : préfère le **RAG**.
- Dépôt public ⇒ tout ce qui est commité est public : aucun secret, aucune URL de tunnel courante dans Git.

## Licence du modèle

LFM Open License v1.0 — libre pour la recherche / usage non commercial, et commercial
sous 10 M$ de CA annuel (au-delà : licence commerciale Liquid AI).
https://huggingface.co/LiquidAI/LFM2.5-8B-A1B-GGUF

## Structure

```
.github/workflows/lfm25-inference.yml   # le pipeline (dispatch + push [deploy-serveur])
README.md                               # ce fichier
CONTEXT.md                              # mémoire de projet (choix, mesures, pièges)
AGENTS.md                               # mode d'emploi pour agents/LLM contributeurs
```
