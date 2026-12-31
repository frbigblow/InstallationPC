# 050-outlook : Outlook

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/050-outlook.ps1`](../../InstallationPCData/scripts/utilisateur/050-outlook.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Demande à l'utilisateur quel Outlook il veut, le met en place et l'ouvre.

| Choix | Ce qui se passe |
|---|---|
| **Outlook web**, coché au départ | Ouvre l'Outlook professionnel, `https://outlook.cloud.microsoft/mail/`, dans le [navigateur par défaut](#navigateur). Avec Edge ou Chrome, l'utilisateur se connecte, puis l'installe comme application : le navigateur ne permet pas de le faire à sa place sans droits administrateur. Une petite fenêtre explique où cliquer et se ferme seule une fois l'application installée |
| **Outlook du Microsoft Store** | Installe le nouvel Outlook pour cet utilisateur, sans droits administrateur, avec `winget` et le Microsoft Store. En cas d'échec, sa page du Store s'ouvre |
| **Outlook classique** | Ouvre celui d'Office. Proposé seulement s'il est installé |
| **Je n'ai pas de mail** | L'étape est ignorée |

Un Outlook déjà installé est simplement ouvert. Relancer l'étape permet d'en changer ; rien n'est désinstallé. Le choix est gardé : l'étape [`070-signature`](utilisateur-070-signature.md) peut rouvrir le même Outlook.

Windows 11 livre souvent une version vide du nouvel Outlook (1.0.0.0), qui ne sait que télécharger la vraie : elle compte comme absente.

Une application Outlook.com personnelle (`outlook.live.com`) porte le même nom, mais n'est pas prise pour celle de l'entreprise : le programme regarde l'adresse (Edge) ou le numéro de l'application (Chrome).

## Raccourci sur le Bureau
Cette étape n'en crée pas. Il se choisit, avec la version d'Outlook, dans la dernière étape : [`999-raccourcis`](utilisateur-999-raccourcis.md).

## Navigateur
Outlook web suit le navigateur par défaut de l'utilisateur. Pour un nouvel utilisateur, c'est celui choisi au début de la phase 4 ([`030-applis-par-defaut`](030-applis-par-defaut.md)). Il peut en choisir un autre à la première étape, [`005-applis-par-defaut`](utilisateur-005-applis-par-defaut.md), qui passe avant celle-ci. S'il en change plus tard, relancer l'étape Outlook l'installe dans le nouveau.

| Navigateur par défaut | Outlook web |
|---|---|
| Edge, Chrome | Application installée par ce navigateur, avec son raccourci dans le menu Démarrer |
| Firefox, autres | La page s'ouvre dans le navigateur, sans application |

## Licences
Le nouvel Outlook et l'Outlook classique demandent une licence qui contient les applications Office. Les licences pour les employés de terrain (Frontline) ne donnent droit qu'à Outlook sur le web et sur téléphone : [page de Microsoft](https://learn.microsoft.com/en-us/microsoft-365-apps/outlook/get-started/licensing-options). Le programme ne peut pas lire la licence de l'utilisateur, la fenêtre le prévient donc seulement.
