# 085-navigateurs : Mots de passe et favoris

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/085-navigateurs.ps1`](../../InstallationPCData/scripts/utilisateur/085-navigateurs.ps1). [Retour à la documentation](../DOCUMENTATION.md)

L'utilisateur importe ses mots de passe (`.csv`) et ses favoris (`.html`) dans Chrome, Edge ou Firefox. Aucun navigateur ne laisse un script importer des mots de passe à sa place : chaque bouton ouvre le navigateur, et l'utilisateur y choisit son fichier.

## La fenêtre
Une ligne par navigateur, avec deux boutons : **Mots de passe (.csv)** et **Favoris (.html)**. Un navigateur absent est grisé. Après un clic, la fenêtre se met en bas à droite, reste devant et affiche la marche à suivre.

| Navigateur | Page | Ouverture |
|---|---|---|
| Chrome, mots de passe | `chrome://password-manager/settings` | Adresse copiée, à coller |
| Chrome, favoris | `chrome://settings/importData` | Adresse copiée, à coller |
| Edge, les deux | `edge://settings/profiles/importBrowsingData` | Adresse copiée, à coller |
| Firefox, les deux | `about:preferences#general-migrate` | Directe |

Chrome et Edge refusent qu'un programme ouvre leurs pages internes. Le bouton copie donc l'adresse, et la fenêtre l'annonce en vert : **Copie dans votre presse-papiers**, avec l'adresse. L'utilisateur la colle dans la barre d'adresse (Ctrl + V, puis Entrée). Ce que contenait le presse-papiers est remplacé.

## Fin de l'étape
- **Terminer** : si un import de mots de passe a été ouvert, un rappel conseille d'abord de supprimer le `.csv`, où les mots de passe sont lisibles. Un second clic ferme la fenêtre. L'étape ne supprime aucun fichier.
- **Rien a importer**, ou **Terminer** sans avoir rien ouvert : étape ignorée.

L'étape note dans le journal les pages ouvertes. Elle ne peut pas savoir si l'import a réussi.

## À savoir
- Pages vérifiées avec Chrome 159, Edge 159 et Firefox 162 sous Windows 11. Si un navigateur déplace sa page, changer l'adresse dans `$Navigateurs`, en haut du script.
- Une GPO qui interdit l'import ou l'enregistrement des mots de passe dans un navigateur s'applique aussi ici.
