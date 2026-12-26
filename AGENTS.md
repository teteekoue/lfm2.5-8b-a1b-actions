# AGENTS.md — Pour tout agent / LLM contribuant à ce dépôt

> Lis **`CONTEXT.md`** avant d'agir. Langue de travail : **français**.
> Ce dépôt règle une contrainte dure : tout doit tourner **gratuitement et sans GPU**
> sur les runners publics GitHub Actions.

## Invariants (ne jamais casser)
1. **Gratuit uniquement** : dépôt public, `ubuntu-latest`, pas de GPU, pas de runners
   payants, pas d'hébergement self-hosted sans demande explicite du propriétaire.
2. **Repo public ⇒ tout est public** : aucun secret, aucune clé, aucune URL de tunnel
   en cours de validité ne doit être écrit dans Git, les commits, les issues ou les PR.
   Le `LLAMA_API_KEY` va dans **Settings → Secrets and variables → Actions**.
3. **PR vers `main` obligatoire** ; jamais de push direct sur `main` ;
   une seule branche d'agent par session.
4. **Sampling et contexte** : temp 0.2 / top_k 80 / repeat_penalty 1.05 ; le seul modèle
   est Huihui LFM2.5-8B-A1B Abliterated i1 Q4_K_M ; contexte fixe **131072** ;
   KV cache **q8_0** ; `-t 4`. Ne pas « optimiser » sans mesure.
5. **Modèle reasoning** : budget `max_tokens` ≥ 1024–2048 ; `content` vide n'est pas
   un bug (cf. README). Toute génération affichée aux humains doit distinguer
   `reasoning_content` de `content`.

## Le workflow en 30 secondes
`.github/workflows/lfm25-inference.yml` — job unique `inference`, permissions minimales
`deployments: write` pour publier l'URL éphémère.
- Dispatch manuel (humain) : **Actions → Run workflow** avec `mode` / `prompt`.
  Le modèle ablitéré, le contexte 131072 et la durée maximale de 5 h depuis le
  démarrage du job sont fixes.
- L'API du mode serveur exige `LLAMA_API_KEY` ; ne jamais ouvrir le tunnel sans authentification.
- Push avec `[deploy-serveur]` dans le message sur `main` : mode serveur forcé
  (contexte 131072, arrêt après 5 h depuis le démarrage du job). Push sans marqueur
  ⇒ smoke test en contexte 131072.
- Les pull requests qui modifient le workflow lancent aussi un test smoke.
- En mode serveur, l'URL active est publiée dans le statut GitHub Deployment `llama-api` ;
  `bash scripts/current-api-url.sh` la récupère sans lire les logs.
- Cache `actions/cache` clé `lfm25-abliterated-8b-a1b-q4km-v3` : restore binaires + modèle ;
  `save-always: true` ; le step de vérification re-télécharge le modèle si taille < 4 Go.
- Construire avec `GGML_NATIVE=OFF` : les runners GitHub Actions peuvent exposer des jeux
  d'instructions CPU différents ; ne jamais restaurer un binaire optimisé pour un hôte.

## Recettes (gh CLI)
```bash
gh run list --branch <branche> --limit 3
gh run view <id> --json jobs --jq '.jobs[0].steps[] | "\(.conclusion)\t\(.name)"'
gh run view <id> --json conclusion,url
gh pr create --base main --head <branche> --title "…" --body "…"
gh pr merge <N> --merge            # op autonome — ne pas chaîner après gh pr edit
gh workflow run lfm25-inference.yml --ref main -f mode=serveur   # 403 si token App : c'est normal
```

## Vérification d'un déploiement
L'URL du tunnel n'apparaît que dans les **logs** (étape « Mode serveur — installer
cloudflared… ») et le **résumé** du job. Le sandbox agent ne peut pas joindre
`*.trycloudflare.com` ⇒ la validité finale se vérifie **côté humain** :
```bash
curl -s $URL/health            # {"status":"ok"}
curl -s $URL/v1/models | jq .
```
Et les métriques côté serveur sont dans le résumé du run (étape « Benchmark »).

## Dépannage
| Symptôme | Cause probable | Action |
|---|---|---|
| Recompilation + re-téléchargement | pas de cache sur cette branche | normal la 1ʳᵉ fois (~10–15 min) ; vérifier « Post Cache » ✅ en fin de run |
| Step smoke/serveur en échec | régression du script | step `Logs (en cas d'échec)` ; corriger ; le push sur le workflow redéclenche le test (si le trigger vise la branche) |
| Quick Tunnel KO | échec cloudflared côté runner | lire `cloudflared.log` dans les logs de l'étape ; souvent transitoire → réessayer |
| `content: ""` / troncature | CoT dépasse `max_tokens` | doubler `max_tokens` ; afficher `reasoning_content` |
| Run coupé avant 5h | préparation du modèle/build ou runner interrompu | le délai de 5 h commence au début du job; vérifier le statut et les étapes du run |
| Restauration de cache « bizarre » | corruption > 10 Go ou zstd | vérifier tailles (step vérification) ; incrémenter la clé `v3` si besoin |

## Politique de contribution
1. Une PR = un périmètre ; titre préfixé `feat:` / `fix:` / `docs:` / `chore:`.
2. Toute modif de workflow ⇒ run de validation sur la pull request **avant** merge.
3. Mettre à jour `CONTEXT.md` (décisions nouvelles) dans la **même** PR.
4. Ne jamais suggérer un contournement de la limite d'allowlist réseau ou de
   l'authentification GitHub Apps — la limite est la contrainte de conception.

## Sortie attendue d'une session réussie
Branche verte (CI) → PR mergée → `main` à jour → `CONTEXT.md` mis à jour →
liens des runs/PR reportés dans la conversation (l'agent ne « voit » pas les logs,
les conclusions d'étapes font foi).
