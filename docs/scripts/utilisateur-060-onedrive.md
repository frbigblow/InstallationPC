# 060-onedrive : OneDrive

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/060-onedrive.ps1`](../../InstallationPCData/scripts/utilisateur/060-onedrive.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ouvre une fenêtre avec deux boutons :

- **Configurer OneDrive** ouvre la connexion, puis la fenêtre de sauvegarde de OneDrive. La consigne est de laisser seulement **Documents** ; l'utilisateur ajoute le Bureau ou les Images s'il le veut.
- **Je n'ai pas OneDrive** ferme OneDrive et le retire du démarrage automatique de cet utilisateur. Rien n'est désinstallé.

Une fois le compte connecté, la fenêtre montre son adresse et les dossiers sauvegardés. Les boutons deviennent **Choisir les dossiers** et **Terminer**.

## Résultat
| Cas | Fin de l'étape |
|---|---|
| Documents est sauvegardé | Réussie |
| Connecté, mais Documents n'est pas sauvegardé | Avertissement |
| Fenêtre fermée avant la fin de la connexion | Avertissement |
| « Je n'ai pas OneDrive » | Réussie, OneDrive ne s'ouvre plus au démarrage |
| OneDrive absent du PC ou bloqué par une GPO | Une fenêtre le dit, étape ignorée |

## À savoir
- Le PC ne peut pas savoir si la licence Microsoft 365 contient OneDrive : c'est l'utilisateur qui répond.
- Sans droits administrateur, les dossiers ne peuvent pas être cochés à la place de l'utilisateur.
- Seul un compte professionnel compte. Un OneDrive personnel n'est pas reconnu.
- La fenêtre de sauvegarde est ouverte par l'adresse `odopen://kfmWizard`, celle des Paramètres de Windows 11. Microsoft ne la documente pas : si elle ne s'ouvre plus un jour, la fenêtre de l'étape donne aussi le chemin à la main.
- Le démarrage automatique est coupé comme dans le Gestionnaire des tâches. Relancer l'étape et choisir **Configurer OneDrive** le rallume.
- Si OneDrive est installé pour tout le PC et démarre pour tous, seul un administrateur peut le couper : l'étape finit en avertissement.
- Si OneDrive n'est pas encore installé dans le profil, l'étape lance l'installateur livré avec Windows.
