# 030-imprimantes : Imprimantes

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/030-imprimantes.ps1`](../../InstallationPCData/scripts/utilisateur/030-imprimantes.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ouvre une fenêtre pour installer ses imprimantes réseau, en plus de celles posées par GPO :

1. choisir le **serveur** d'impression. S'il n'y en a qu'un, il est choisi d'office ;
2. choisir son **site**, qui filtre la liste ;
3. cocher ses imprimantes, affichées avec leur nom complet et leur emplacement ;
4. choisir l'**imprimante par défaut**, ou ne pas la changer.

Le bouton **Peripheriques et imprimantes** ouvre l'ancienne fenêtre de Windows, sous Windows 10 comme sous Windows 11. Après un ajout ou un retrait dans cette fenêtre, **Actualiser** met la liste à jour.

Les cases cochées sont gardées en changeant de site ou de serveur : on peut en prendre sur plusieurs serveurs. L'installation se fait après la fenêtre, avec le compte de la session Windows.

## Réglages
Dans `reglages.json`, rubrique `Imprimantes`. Exemple avec des noms inventés :

```json
"Imprimantes": {
  "Separateur": "-",
  "Serveurs": [
    { "Nom": "Impression principal", "Adresse": "srv-impression" },
    { "Nom": "Impression atelier", "Adresse": "srv-atelier" }
  ]
}
```

| Champ | Rôle |
|---|---|
| `Separateur` | Ce qui sépare le site du reste du nom. Avec `-`, « H02 - Copieur Appros » va dans le site « H02 ». Seul le premier compte. Vide : `-` |
| `Nom` | Texte affiché dans la fenêtre |
| `Adresse` | Nom du serveur, sans `\\` ni partage. Prendre son nom, pas son adresse IP |

La liste des imprimantes est lue sur le serveur à chaque ouverture : rien à changer ici quand une imprimante est ajoutée. Seules les imprimantes partagées sont montrées. Un nom sans séparateur va dans « Autres ».

## À savoir
- **Pilotes :** ils viennent du serveur. Windows doit autoriser les utilisateurs à les installer (GPO « Pointer et imprimer »), sinon il demande un administrateur dès que le pilote n'est pas déjà sur le PC. En cas de refus, l'étape finit en avertissement avec le nom de l'imprimante, et installe les autres.
- **Déjà installée**, par une GPO par exemple : l'imprimante est cochée en gris, et l'étape n'y touche pas.
- **Retirer une imprimante :** avec le bouton **Peripheriques et imprimantes**.
- **Imprimante par défaut :** en choisir une coupe le réglage « Laisser Windows gérer mon imprimante par défaut », sinon Windows la changerait à chaque impression.
- **Serveur absent :** la fenêtre le dit. **Actualiser** réessaie.
- **Relancer l'étape** permet d'en ajouter plus tard.
- **Aucun serveur dans les réglages :** la fenêtre s'ouvre quand même et le dit. Le bouton **Peripheriques et imprimantes** et le choix de l'imprimante par défaut restent utilisables. Sans choix, l'étape finit en « Ignorée ».
