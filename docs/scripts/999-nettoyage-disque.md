# 999-nettoyage-disque : Nettoyage du disque

Phase 4, script [`InstallationPCData/scripts/phase4/999-nettoyage-disque.ps1`](../../InstallationPCData/scripts/phase4/999-nettoyage-disque.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Dernière étape de la phase 4 : son numéro 999 la garde à la fin quand on en ajoute d'autres. Seul le [contrôle final](controle-final.md) passe après. Windows 10 et 11.

## Ce qui est effacé

| Élément | Emplacement |
|---|---|
| Fichiers temporaires de Windows | `C:\Windows\Temp` |
| Fichiers temporaires de chaque utilisateur du PC | `C:\Users\<nom>\AppData\Local\Temp` |
| Téléchargements de Windows Update | `C:\Windows\SoftwareDistribution\Download` |
| Cache de l'optimisation de livraison | Vidé par la commande de Windows `Delete-DeliveryOptimizationCache` |
| Tout ce que coche l'étape dans l'outil **Nettoyage de disque** de Windows | Voir ci-dessous |

Seul le contenu des dossiers temporaires et de téléchargement est effacé, pas les dossiers eux-mêmes. L'historique de Windows Update est gardé.

## Nettoyage de disque de Windows
L'étape lance l'outil de Windows (`cleanmgr`), avec les droits administrateur, comme le bouton **Nettoyer les fichiers système**. Elle coche :

- les anciennes versions des mises à jour ;
- `Windows.old` et les restes d'une mise à niveau de Windows ;
- les anciens pilotes ;
- les fichiers inutiles de Defender ;
- les rapports d'erreurs et les fichiers d'écran bleu ;
- les caches : Internet, miniatures, DirectX ;
- les autres restes de Windows, dont la liste est `$Cases`, en haut du script.

**Sans retour possible :** après cette étape, on ne peut plus revenir à la version précédente de Windows ni à un ancien pilote, et une mise à jour déjà installée peut ne plus se désinstaller.

Une fenêtre de Windows montre l'avancement et se ferme seule. Il n'y a rien à cliquer. L'outil peut rester bloqué à la fin tant que la souris ne bouge pas : l'étape le réveille elle-même. Après de grosses mises à jour, cela peut durer longtemps : l'étape l'arrête après 90 minutes, avec un avertissement.

## Ce qui n'est jamais touché
- Les dossiers personnels (Bureau, Documents, Téléchargements...), l'historique des fichiers et la corbeille. Leurs cases restent décochées dans l'outil de Windows.
- `InstallationPCData`, installateurs compris.
- Les fichiers d'installation de Windows (case « Fichiers d'installation ESD »), qui servent à réinitialiser le PC.
- Les fichiers que Windows doit encore déplacer au prochain démarrage pour finir une installation.

## Déroulement
- Un fichier utilisé est gardé, sans avertissement. Son nom est dans le journal, en ligne DEBUG.
- Les services Windows Update et BITS sont arrêtés le temps de vider les téléchargements, puis relancés s'ils tournaient.
- **Mise à jour en cours, ou qui attend un redémarrage :** ses téléchargements sont gardés, l'outil de Windows n'est pas lancé et l'étape finit en avertissement. Redémarrer le PC, puis relancer l'étape.
- L'espace libre avant et après est noté dans le journal.

L'étape ne pose pas de question et ne redémarre pas le PC. Elle peut être relancée sans risque.
