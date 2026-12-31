# 005-applis-par-defaut : Applications par défaut

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/005-applis-par-defaut.ps1`](../../InstallationPCData/scripts/utilisateur/005-applis-par-defaut.ps1). [Retour à la documentation](../DOCUMENTATION.md)

L'utilisateur choisit ses applications par défaut dans des listes déroulantes, puis confirme dans les Paramètres de Windows. Windows interdit aux scripts de changer ces choix à sa place : l'étape ouvre la bonne page, mais ne modifie rien elle-même.

## La fenêtre
Une ligne par catégorie : navigateur, PDF, mail, vidéo, musique, images.

- **Votre choix** : liste des applications installées qui déclarent savoir ouvrir ce type, celles de Windows comprises (Photos, Lecteur multimédia, Paint...). Une application installée plus tard y apparaît toute seule. En vert : l'application conseillée est en place. En jaune : une autre application. En bleu : choisie, pas encore confirmée dans Windows.
- **Conseillée** : l'application choisie en phase 4 ([`030-applis-par-defaut`](030-applis-par-defaut.md)). Si cette étape n'a pas été faite, ou si l'application n'est plus là : la première installée parmi celles de `$Categories`, en haut du script. **Au choix** : aucune n'est installée.
- **Confirmer** : rouvre la page des Paramètres pour un choix en attente.

Choisir une application ouvre sa page dans les Paramètres, et le bas de la fenêtre dit où cliquer. La fenêtre relit Windows toutes les 1,5 seconde.

- **Navigateur** : un clic sur **Définir par défaut**.
- **Autres catégories** : cliquer sur la ligne du type (par exemple `.pdf`), choisir l'application, puis **Définir par défaut**.

Rien n'est obligatoire. **Terminer** prévient une fois si un choix n'est pas confirmé, puis laisse les choix de Windows. L'étape finit en réussite et note les applications dans le journal.

## Selon Windows
| Windows | Page ouverte |
|---|---|
| 11, version 23H2 ou plus récente ; 21H2 et 22H2 avec les mises à jour d'avril 2023 | Celle de l'application choisie ([documentation de Microsoft](https://learn.microsoft.com/windows/apps/develop/launch/launch-default-apps-settings)) |
| 10, ou 11 plus ancien | Page générale **Applications par défaut** |

## À savoir
- Une application absente de la liste n'a pas déclaré ce type à Windows (clé `RegisteredApplications`), par exemple 7-Zip.
- La fenêtre s'ouvre à chaque lancement de l'étape, seule ou avec **Tout lancer**, même si un lancement précédent a été arrêté.
- Chaque catégorie est jugée sur un seul type : `https`, `.pdf`, `mailto`, `.mp4`, `.mp3` et `.jpg`. Les autres types, par exemple `.mkv`, ne sont pas vérifiés.
- Cette étape passe en premier : [`050-outlook`](utilisateur-050-outlook.md) et [`999-raccourcis`](utilisateur-999-raccourcis.md) ont besoin du navigateur choisi ici.
- Quand l'étape est refaite, si l'utilisateur a choisi un autre Outlook que le classique dans [`050-outlook`](utilisateur-050-outlook.md), le mail reste **Au choix**.
- Si une GPO impose les applications par défaut, la fenêtre prévient que Windows peut remettre ses choix à la prochaine ouverture de session.
