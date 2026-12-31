# 020-lecteurs : Lecteurs réseau

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/020-lecteurs.ps1`](../../InstallationPCData/scripts/utilisateur/020-lecteurs.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ouvre une fenêtre pour ajouter et retirer ses lecteurs réseau :

- en haut, la liste déroulante des partages de `reglages.json`, celle des lettres libres et le bouton **Ajouter** ;
- en dessous, le tableau des lecteurs réseau de la session et les boutons **Autre partage...** et **Retirer**.

**Ajouter** connecte tout de suite. Si un compte est nécessaire, une fenêtre demande le login, le mot de passe et le domaine, facultatif. La case **Utiliser mon utilisateur Microsoft** prend à la place le compte de la session Windows, du domaine ou du PC, sans rien taper. Elle est cochée au départ, sauf pour un compte commun ou si ce compte vient d'être refusé. La fenêtre reste ouverte tant que la connexion est refusée. Les lecteurs sont persistants : ils reviennent à chaque ouverture de session, avec leur compte. Relancer l'étape permet d'en ajouter ou d'en retirer plus tard.

**Autre partage...** ajoute un partage absent des réglages. L'utilisateur tape son chemin (`\\serveur\partage`) et choisit une lettre, puis le compte est demandé de la même façon. Une session du domaine essaie d'abord son propre compte, sans rien demander. Si `reglages.json` a déjà un partage sur ce serveur, c'est la sorte de compte de ce partage qui sert.

## Réglages
Dans `reglages.json`, rubrique `Lecteurs`. Exemple avec des noms inventés :

```json
"Lecteurs": [
  { "Lettre": "S", "Nom": "Commun", "Chemin": "\\\\serveur\\commun", "Compte": "session" },
  { "Lettre": "P", "Nom": "Mon dossier", "Chemin": "\\\\nas\\prives", "Compte": "utilisateur" },
  { "Lettre": "T", "Nom": "Photos", "Chemin": "\\\\nas2\\photos", "Compte": "commun", "Utilisateur": "photos" },
  { "Lettre": "X", "Nom": "Public", "Chemin": "\\\\nas3\\public", "Compte": "ouvert" }
]
```

| Champ | Rôle |
|---|---|
| `Lettre` | Lettre proposée, de D à Z. L'utilisateur peut en choisir une autre. Vide ou déjà prise : la première lettre libre à partir de J est proposée |
| `Nom` | Texte affiché dans la fenêtre et dans l'Explorateur |
| `Chemin` | Partage, chaque `\` étant doublé en JSON. `%USERNAME%` est accepté |
| `Compte` | Sorte de compte, voir ci-dessous. Vide : `session` |
| `Utilisateur` | Nom du compte commun |

| `Compte` | Ce que l'utilisateur tape |
|---|---|
| `session` : son compte du domaine | Rien. La fenêtre du compte ne s'ouvre que si le serveur refuse ce compte, ou si la session est hors domaine |
| `utilisateur` : son compte sur le NAS | Décocher la case, puis le login et le mot de passe |
| `commun` : un compte partagé | Le mot de passe seulement, le nom vient des réglages |
| `ouvert` : partage sans compte | Rien |

Le mot de passe d'un compte commun n'a pas de place dans `reglages.json` : tous les utilisateurs du PC peuvent lire ce fichier.

## À savoir
- **Domaine vide :** le login est un compte du serveur lui-même. On peut aussi taper `DOMAINE\login`.
- **Compte demandé une seule fois :** un deuxième partage du même serveur s'ajoute avec le compte déjà donné.
- **Partage ouvert :** les Windows 11 récents (24H2 et suivants, Pro compris) bloquent par défaut les partages en accès invité. La fenêtre le signale. Un compte commun, même simple, évite ce blocage.
- **Mot de passe :** il va seulement dans le Gestionnaire d'identification de Windows, pas dans le journal ni dans les réponses du programme.
- **Un compte par serveur :** Windows refuse deux comptes pour le même nom de serveur. S'il en faut deux, écrire le serveur autrement pour le second, par exemple par son adresse IP.
- **Lettres déjà prises** par un disque ou un autre lecteur réseau : elles ne sont pas dans la liste.
- **Changer de lettre :** retirer le lecteur, puis l'ajouter avec la nouvelle.
- **Lecteur déjà posé**, par une GPO ou à la main : il apparaît dans le tableau, même s'il n'est pas dans les réglages.
- **Retirer** le dernier lecteur d'un serveur fait aussi oublier son compte à Windows, pour pouvoir en donner un autre.
- **Serveur absent :** la fenêtre le dit. Relancer l'étape une fois au bureau.
- **Aucun lecteur dans les réglages :** la fenêtre s'ouvre quand même, avec **Autre partage...**. Si rien n'est ajouté, l'étape finit en « Ignorée ».
