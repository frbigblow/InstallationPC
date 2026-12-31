# 020-pilotes : Pilotes

Phase 1, script [`InstallationPCData/scripts/phase1/020-pilotes.ps1`](../../InstallationPCData/scripts/phase1/020-pilotes.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Installe les pilotes proposés par Windows Update. Aucun logiciel de fabricant n'est installé. La recherche se fait toujours sur les serveurs de Microsoft, même si un serveur de mises à jour interne est configuré.

**Mode liste :** avec `$Installer = $false`, en haut du script, il cherche et liste les pilotes sans rien télécharger ni installer, et finit toujours par un avertissement.

| PC | Pilotes installés |
|---|---|
| Dell, HP, Asus (`$MarquesCompletes`) | Tous ceux proposés par Windows Update |
| Autres marques, PC assemblés | Seulement ceux des périphériques sans pilote ou en erreur |

- La marque vient de `010-verifications`, sinon elle est relue sur le PC. Un PC assemblé est reconnu à son modèle générique, par exemple `System Product Name`.
- Les pilotes laissés de côté sont notés dans le journal, avec la raison.
- Jamais installés : BIOS, firmwares et composants logiciels fournis par Dell, HP ou Asus.
- Tout est téléchargé avant d'installer, car un pilote réseau peut couper la connexion.
- Après l'installation, une nouvelle recherche est faite, 3 passes au maximum. Elle n'est pas faite si un pilote demande un redémarrage.
- Avertissement : Windows Update ne répond pas, Windows installe déjà des mises à jour depuis plus de 15 minutes, pilote raté (les autres continuent), ou périphérique toujours sans pilote ou en erreur (nom et identifiant matériel donnés).
- Un périphérique désactivé et un port PS/2 sans clavier ni souris sont ignorés. Une carte graphique sur l'affichage de secours de Windows compte comme sans pilote.
- Un redémarrage est demandé seulement si un pilote en a besoin.
- Windows peut aussi installer des pilotes de lui-même, en dehors de cette étape.

## Réglages
En haut du script :

| Réglage | Valeur | Rôle |
|---|---|---|
| `$Installer` | `$true` | `$false` : lister seulement |
| `$MarquesCompletes` | Dell, HP, Hewlett-Packard, ASUS | Marques qui reçoivent tous les pilotes proposés |
| `$PassesMax` | 3 | Nombre de recherches au maximum |
| `$AttenteMaxMin` | 15 | Minutes d'attente si Windows installe déjà des mises à jour |

L'étape est arrêtée après 120 minutes (en-tête `Delai`).
