# 030-systeme : Réglages système

Phase 3, script [`InstallationPCData/scripts/phase3/030-systeme.ps1`](../../InstallationPCData/scripts/phase3/030-systeme.ps1). [Retour à la documentation](../DOCUMENTATION.md)

| Réglage | Effet |
|---|---|
| Démarrage rapide | Coupé : éteindre le PC l'éteint vraiment |
| IPv4 | Utilisé avant IPv6, qui reste actif |
| Écran bleu | Affiche les détails de l'erreur |
| Logiciels du BIOS | Windows refuse ceux que le fabricant réinstalle tout seul |
| Pavé numérique | Actif dès l'écran de connexion (Verr. num.), pour tous les utilisateurs, présents et futurs |

Ces réglages comptent après le prochain redémarrage. La mise en veille et la veille prolongée ne sont pas touchées : elles sont gérées par GPO.

## Pavé numérique
- Rien n'est forcé : chacun peut le couper avec la touche Verr. num. Windows retient l'état de la touche à la fermeture de la session.
- Le démarrage rapide pourrait faire ignorer ce réglage : il est coupé par cette même étape.
- Le BIOS a parfois son propre réglage (*NumLock*), que le script ne peut pas changer.
- **Portable sans pavé séparé :** sur quelques anciens modèles, Verr. num. transforme des lettres en chiffres. Si un mot de passe est refusé, couper Verr. num.

## Disque
L'étape vérifie aussi le disque de Windows, sans rien changer :

- **Disque dur au lieu d'un SSD, ou TRIM désactivé :** avertissement.
- **Type non précisé**, fréquent sur une machine virtuelle : simple information.

**La « défragmentation » planifiée reste active, volontairement.** Sur un SSD, cette tâche de Windows (*Optimiser les lecteurs*) envoie surtout le TRIM, qui indique au disque les blocs libres et l'aide à rester rapide. La couper supprimerait cet entretien.

L'étape ne pose pas de question et ne redémarre pas le PC. Un réglage qui échoue donne un avertissement avec son nom, et les autres continuent. Chaque valeur écrite est dans le journal, en lignes DEBUG. L'étape peut être relancée sans risque.
