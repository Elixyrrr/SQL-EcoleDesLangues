# Déclaration d'usage de l'IA · groupe 07 (École de langues)

## 1. Outils utilisés

| Membre | Outil |
|---|---|
| Ilyes | Claude (Anthropic) |
| Nicolas | *[à compléter par Nicolas]* |
| Racim | *[à compléter par Racim]* |
| Heriol | *[à compléter par Heriol]* |

## 2. Pour quoi faire (Ilyes)

- **Règles de gestion (L1) :** aide à la rédaction, pour garder leur cohérence avec les données des CSV.
- **ADR-01 :** format de l'ADR (structure du modèle du cours) et sa version Word.
- **Journal de bord :** aide à la rédaction.

## 3. Ce que j'ai gardé, ce que j'ai corrigé

- **Règles de gestion :** j'ai gardé les 16 règles, chacune vérifiée par rapport aux CSV du groupe. J'ai corrigé la place du statut, déplacé dans DEMANDE pour respecter R10 (voir le cas ci-dessous).
- **ADR-01 :** j'ai gardé la structure du modèle du cours et la version Word. L'ADR a été relue et validée par Nicolas avant d'être acceptée.
- **Journal de bord :** j'ai gardé la mise en forme par date et par rubrique. J'ai corrigé la date de la première entrée, remplacée par le 28/11, date réelle de mon analyse et de mon premier schéma, et j'ai fait retirer la section « Reste à faire ».

## 4. Cas où l'IA s'est trompée

- **Statut placé dans INSCRIPTION au lieu de DEMANDE.** La règle R10 rattachait le statut à la demande, mais l'IA m'avait conseillé de le laisser dans INSCRIPTION. Détecté par Nicolas au L3 : la dépendance fonctionnelle id_demande → statut montrait qu'INSCRIPTION n'était pas en 2NF. Corrigé en déplaçant le statut dans DEMANDE, sur le schéma entité-association et sur le schéma relationnel.
