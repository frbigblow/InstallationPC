# 015-logiciels-winget : Logiciels winget

Phase 3, script [`InstallationPCData/scripts/phase3/015-logiciels-winget.ps1`](../../InstallationPCData/scripts/phase3/015-logiciels-winget.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Installe pour tout le PC les logiciels courants, les composants Microsoft et une suite bureautique, avec winget.

## Au début de la phase
Une fenêtre demande quoi installer. Fenêtre fermée : la phase ne démarre pas.

| Au départ | Logiciels |
|---|---|
| Cochés | Chrome, Firefox, 7-Zip, VLC, Adobe Acrobat Reader, Foxit PDF Reader, Microsoft Teams, UniGetUI, Bulk Crap Uninstaller, Visual C++ (x64 et x86), .NET 10 Desktop |
| Décochés | .NET 8 et 9 Desktop, que [Microsoft ne corrige plus](https://devblogs.microsoft.com/dotnet/dotnet-8-9-end-of-support/), et .NET Framework 3.5, pour de vieux logiciels |

**Suite bureautique :** deux cases, LibreOffice et Microsoft 365, décochées au départ. Elles peuvent être cochées ensemble. Un Office déjà présent, souvent mis par le fabricant, est signalé dans la fenêtre. Il n'est jamais supprimé.

## Microsoft 365
Suite de bureau complète en 64 bits et en français : Word, Excel, PowerPoint, Outlook classique, etc. Le nouvel Outlook et Skype Entreprise sont écartés. Si le nouvel Outlook est déjà dans Windows, l'étape n'y touche pas.

Chaque utilisateur active Office en ouvrant sa session Microsoft 365. La licence doit donner droit aux versions de bureau.

## Teams
Installé pour tous les utilisateurs du PC, présents et futurs. Windows 11 contient déjà un Teams vide (version 1.0.0.1), qui ne sait que télécharger le vrai : l'étape le remplace.

## Pendant la phase
1. Active winget dans la session, ou l'installe s'il est absent ou trop ancien.
2. Installe chaque logiciel, sans fenêtre. Un logiciel déjà installé est passé, sans mise à jour.
3. Demande un redémarrage à la fin si un logiciel en a besoin, y compris ceux de [`010-logiciels-installateurs`](010-logiciels-installateurs.md). Il faut ensuite rouvrir la session.

Un échec est un avertissement : les autres logiciels sont installés quand même. Relancer l'étape pour réessayer. Un logiciel qui dépasse 90 minutes est laissé de côté.

## Changer la liste
Dans `InstallationPCData/scripts/reglages.json` sur le dépôt, ou dans le `reglages.json` placé à côté du programme, rubrique `Winget`. La rubrique du second remplace entièrement celle du premier.

```json
{ "Nom": "Notepad++", "Id": "Notepad++.Notepad++", "Type": "Application", "Coche": true }
```

- `Id` : identifiant exact donné par `winget search nom`.
- `Note` : texte affiché dans la fenêtre, facultatif.
- `Options` : options ajoutées à celles de l'installateur, facultatif. Pour Adobe Reader, `LANG_LIST=fr_FR` demande le français.
- `Bureautique` : suites cochées au départ, par exemple `["LibreOffice", "Microsoft 365"]`, ou `[]` pour aucune. Un seul nom sans crochets marche aussi.
- `Microsoft365` : `Edition`, `O365BusinessRetail` pour les licences Business ou `O365ProPlusRetail` pour Enterprise, et `Langue`.
