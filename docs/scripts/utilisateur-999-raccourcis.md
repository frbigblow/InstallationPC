# 999-raccourcis : Raccourcis du Bureau

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/999-raccourcis.ps1`](../../InstallationPCData/scripts/utilisateur/999-raccourcis.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Demande à l'utilisateur les raccourcis qu'il veut sur son Bureau. Toujours la dernière étape, car elle propose ce que les autres ont installé.

## La fenêtre
- **Outlook** : une case et le choix de la version. **Outlook web** est toujours proposé, les autres seulement s'ils sont installés, ou choisis à l'étape [`050-outlook`](utilisateur-050-outlook.md).
- **Logiciels** : une case par logiciel de la liste ci-dessous. Un logiciel absent du PC n'apparaît pas.
- **La première fois**, l'Outlook choisi à l'étape Mail et le navigateur par défaut sont cochés, en plus de ce qui est déjà sur le Bureau. **Ensuite**, la fenêtre montre le Bureau tel qu'il est.
- **Ne rien changer** : l'étape est ignorée.

## Ajouter un logiciel à la liste
Dans `reglages.json`, rubrique `Raccourcis`, une ligne par logiciel :

```json
"Raccourcis": [
  { "Nom": "Google Chrome", "Programme": "chrome.exe" },
  { "Nom": "Mon logiciel", "Programme": "%ProgramFiles%\\Mon logiciel\\logiciel.exe" }
]
```

| Champ | Valeur |
|---|---|
| `Nom` | Texte de la case et nom du raccourci |
| `Programme` | Nom du `.exe` si Windows le connaît (registre, `App Paths`), par exemple `excel.exe`. Sinon, son chemin complet |

Une rubrique `Raccourcis` dans le `reglages.json` placé à côté du programme remplace toute la liste : y remettre aussi les navigateurs.

## Ce que fait l'étape
- Un raccourci coché et absent est ajouté. Un raccourci décoché part à la **corbeille**.
- Une seule version d'Outlook reste sur le Bureau : choisir une autre version met l'ancien raccourci à la corbeille.
- Un raccourci est reconnu par ce qu'il ouvre, pas par son nom. S'il a des options, par exemple un site ouvert par Chrome, c'est celui de l'utilisateur : il n'est jamais touché. Les fichiers et les autres icônes non plus.
- Le Bureau déplacé par OneDrive est pris en compte.
- **Outlook web** s'ouvre dans le navigateur par défaut. S'il n'est pas encore installé comme application, son raccourci ouvre la page. Relancer l'étape remplace le raccourci si l'application a été installée ou si le navigateur par défaut a changé.

## Bureau de tout le PC
Un raccourci du Bureau public est visible par tous et ne peut pas être retiré sans droits administrateur. Sa case reste cochée, avec la mention **pour tout le PC**. Pour Outlook classique, le journal le signale. L'étape [`050-nettoyage-bureau`](050-nettoyage-bureau.md) de la phase 4 vide ce Bureau.
