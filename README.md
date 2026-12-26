# Huihui LFM2.5-8B-A1B Abliterated — API CPU gratuite

Ce dépôt lance **Huihui LFM2.5-8B-A1B Abliterated i1 Q4_K_M** avec
[`llama.cpp`](https://github.com/ggml-org/llama.cpp) sur un runner CPU public GitHub Actions.
Le serveur peut être exposé temporairement comme API compatible OpenAI via un Cloudflare
Quick Tunnel. Le workflow utilise uniquement cette variante et configure son contexte à
**131 072 tokens (128k)** avec cache KV `q8_0`.

Le modèle GGUF communautaire (~5,16 Go) vient de
[mradermacher/Huihui-LFM2.5-8B-A1B-abliterated-i1-GGUF](https://huggingface.co/mradermacher/Huihui-LFM2.5-8B-A1B-abliterated-i1-GGUF).
Cette variante est annoncée comme réduisant les refus; son comportement n'est pas évalué
indépendamment ici. Vérifie les conditions de licence du modèle avant tout usage commercial.

## Lancer le service

1. Dans **Settings → Secrets and variables → Actions**, configure le secret `LLAMA_API_KEY`.
   Le workflow conserve la même clé entre les lancements; elle protège l'API publique.
   Ne l'inscris jamais dans le dépôt.
2. Ouvre [Actions → Inference Huihui LFM2.5-8B-A1B Abliterated (128k)](https://github.com/teteekoue/lfm2.5-8b-a1b-actions/actions/workflows/lfm25-inference.yml).
3. Choisis **Run workflow** et `mode=serveur`. Le job s'arrête cinq heures après son
   démarrage; le chargement du modèle est inclus dans ces cinq heures. Le modèle et le
   contexte 128k sont fixes.
4. Récupère l'URL HTTPS temporaire dans le résumé du run ou avec
   `bash scripts/current-api-url.sh` (nécessite `gh` authentifié).

Le mode `smoke` démarre le même modèle avec le même contexte et effectue une requête locale
de validation, sans tunnel public. Un push avec `[deploy-serveur]` dans son message lance le
mode serveur; les autres pushes couverts par le workflow font un smoke test.

## Utiliser l'API

L'URL de tunnel change à chaque lancement et cesse de fonctionner à l'arrêt du job. Utilise
la base URL `https://<url-active>.trycloudflare.com/v1` et le nom de modèle exact
`Huihui-LFM2.5-8B-A1B-abliterated.i1-Q4_K_M`.

```bash
export API_BASE='https://<url-active>.trycloudflare.com'
export LLAMA_API_KEY='<valeur du secret configuré dans GitHub Actions>'

curl "$API_BASE/v1/chat/completions" \
  -H "Authorization: Bearer $LLAMA_API_KEY" \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "Huihui-LFM2.5-8B-A1B-abliterated.i1-Q4_K_M",
    "messages": [{"role": "user", "content": "Bonjour, présente-toi en une phrase."}],
    "max_tokens": 2048,
    "temperature": 0.2,
    "stream": false
  }'
```

Les routes utiles sont `/health`, `/v1/models` et `/v1/chat/completions`. Les requêtes
nécessitent `Authorization: Bearer <LLAMA_API_KEY>`. Pour un SDK OpenAI-compatible, configure
`base_url` avec `https://<url-active>.trycloudflare.com/v1`, la même clé comme `api_key`, et le
nom du modèle ci-dessus. Garde la clé dans un backend ou un gestionnaire de secrets, jamais
dans une application navigateur.

## Paramètres et performances

| Paramètre | Valeur |
|---|---|
| Modèle | Huihui LFM2.5-8B-A1B Abliterated i1 Q4_K_M |
| Contexte llama.cpp | **131 072 tokens (128k)** |
| Cache KV | q8_0 pour K et V |
| Runner | `ubuntu-latest`, CPU, 4 threads |
| Sampling | température 0,2; top-k 80; répétition 1,05 |
| Durée maximale du job serveur | 5 h depuis le démarrage du job (chargement inclus) |
| Taille GGUF | environ 5,16 Go |

`max_tokens` limite la génération et doit laisser de la place dans le contexte pour le prompt.
Le modèle produit du raisonnement dans le champ non standard `reasoning_content` avant sa
réponse dans `content`; prévois un budget de génération généreux (souvent 1024–2048 tokens)
et vérifie `finish_reason` si `content` est vide.

Le débit dépend du runner et de la longueur du contexte. Le test précédent en contexte 32k a
mesuré environ 33,5 tokens/s en génération; le débit à 128k sera rapporté par le benchmark
du nouveau run et peut être inférieur.

## Limites

- Le runner et le Quick Tunnel sont éphémères, non adaptés à la production ou à une forte
  charge; l'URL n'est pas réservée et disparaît à la fin du workflow.
- L'API est joignable publiquement, mais protégée par `LLAMA_API_KEY`. Ne diffuse pas la clé.
- L'inférence se fait sur CPU uniquement; pas de GPU ni d'instance permanente.
- Le cache GitHub conserve le GGUF ablitéré et les binaires llama.cpp pour réduire les
  téléchargements et recompilations.

## Fichiers

- `.github/workflows/lfm25-inference.yml` : téléchargement/cache, smoke test et serveur API.
- `scripts/current-api-url.sh` : récupère l'URL active depuis les GitHub Deployments.
- `CONTEXT.md` : décisions techniques et historique de dépannage.
