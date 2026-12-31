# 030-windows-update : Windows Update

Phase 1, script [`InstallationPCData/scripts/phase1/030-windows-update.ps1`](../../InstallationPCData/scripts/phase1/030-windows-update.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Installe les mises à jour proposées par Windows Update, y compris les facultatives, puis redémarre et reprend jusqu'à ce qu'il ne reste rien, 5 redémarrages au maximum.

**Mode liste :** avec `$Installer = $false`, en haut du script, il cherche et liste sans rien télécharger, installer ni redémarrer, et finit toujours par un avertissement.

| Mise à jour | Choix |
|---|---|
| Sécurité, cumulatives, .NET, Defender, facultatives | Installées |
| Nouvelle version du même Windows (22H2, 25H2...) | Installée quand il ne reste rien d'autre, si Windows Update la propose |
| Pilotes | Mêmes règles que [`020-pilotes`](020-pilotes.md) |
| Préversions, passage de Windows 10 à 11, BIOS et firmwares | Jamais, seulement notés dans le journal |

- Une cumulative facultative, ou une mise à jour facultative avec un numéro de build, est considérée comme une préversion.
- **Mises à jour bloquées** (service désactivé, stratégie, pause) : avertissement, rien n'est installé et aucun réglage n'est modifié. Un serveur interne imposé par une stratégie est respecté.
- Avertissement aussi : Windows Update ne répond pas, mise à jour ratée (les autres continuent), moins de 10 Go libres, ou encore un redémarrage demandé après le cinquième.
- Relancée alors que le PC n'a pas encore redémarré, l'étape s'arrête avec un avertissement.
- Une fenêtre montre les mises à jour, leur état et l'avancement, avec les boutons **Ouvrir WUMT** et **Ouvrir Windows Update**. La fermer pendant l'installation n'arrête rien.
- Quand tout est à jour, elle se ferme seule après 30 secondes. Avant un redémarrage, elle se ferme tout de suite.
- Après un avertissement, elle se ferme aussi seule en [mode automatique](../DOCUMENTATION.md#mode-automatique). Sinon, l'étape attend qu'on la ferme, 30 minutes au maximum.
- Un clic dans la liste arrête le compte à rebours.
- **Ouvrir WUMT** lance directement le programme du dossier `InstallationPCData\software\WUMT`. Si le dossier est vide, un message le dit.
