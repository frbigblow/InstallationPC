# 010-verifications : Vérifications du poste

Phase 1, script [`InstallationPCData/scripts/phase1/010-verifications.ps1`](../../InstallationPCData/scripts/phase1/010-verifications.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Lit le PC sans modifier Windows, fait tous les contrôles, puis affiche un seul bilan. L'étape peut être relancée autant de fois que voulu.

## Contrôles
**Bloquant :** l'étape s'arrête en erreur. Corriger, puis relancer.

| Contrôle | Détail |
|---|---|
| Windows | Windows 10 ou 11, en édition Pro, Entreprise ou Éducation. La version Famille ne peut pas rejoindre un domaine |
| Droits administrateur | Le programme doit être lancé en administrateur |
| Espace libre | Au moins 20 Go sur le disque de Windows |
| Réseau | Une carte connectée, par câble ou en Wi-Fi |

**Avertissement :** le programme demande de continuer, relancer ou arrêter.

| Contrôle | Détail |
|---|---|
| Activation | Windows n'est pas activé |
| Alimentation | PC sur batterie |
| Internet | Pas de réponse du site de test de Microsoft, ou page de connexion à la place (Wi-Fi invité) |
| Domaine à rejoindre | Aucun contrôleur trouvé pour le nom saisi au lancement, court ou complet |
| Heure | Plus de 5 minutes d'écart avec le contrôleur de domaine, sinon avec Internet |
| Redémarrage en attente | Composants Windows, mises à jour ou changement de nom du PC |
| Domaine actuel | PC déjà membre d'un domaine |

**Journal seulement :** marque, modèle, numéro de série, processeur, mémoire, disques internes, version de Windows, TPM, Secure Boot, BitLocker, adresses IP et MAC.

## Cas particuliers
- Un contrôle bloquant ou d'avertissement impossible à lire devient un avertissement. Une information du journal impossible à lire est seulement notée.
- Sans réseau, Internet, le domaine et l'heure ne sont pas testés.
- Si aucun serveur ne donne l'heure, elle est notée comme non vérifiée, sans avertissement.

## Valeurs gardées
`Marque`, `Modele` et `NumeroSerie`, pour les étapes suivantes : `Get-Valeur 'Modele'`. Le numéro de série est vide si le fabricant ne l'a pas renseigné.

## Réglages
En haut du script : `$EspaceMinGo` (20), `$DecalageMaxMin` (5), `$UrlTest` et `$TexteTest` (test d'Internet).
