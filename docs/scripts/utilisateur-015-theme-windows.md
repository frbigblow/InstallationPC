# 015-theme-windows : Thème Windows

Mode utilisateur, script [`InstallationPCData/scripts/utilisateur/015-theme-windows.ps1`](../../InstallationPCData/scripts/utilisateur/015-theme-windows.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Demande à l'utilisateur s'il veut Windows en sombre ou en clair, avec une capture d'exemple de chaque. Le choix vaut pour Windows (barre des tâches, menu Démarrer) et pour les applications.

## À savoir
- Le sombre est déjà mis pour les nouveaux utilisateurs par [`010-profil-default`](010-profil-default.md). La première fois, il est coché : **Choisir** suffit pour le garder. Si l'étape est relancée, c'est le thème en place qui est coché.
- Le changement est immédiat, sans redémarrage ni fermeture de session. Une application déjà ouverte peut garder ses couleurs jusqu'à ce qu'on la relance.
- Rien n'est bloqué : l'utilisateur peut changer ensuite dans **Paramètres > Personnalisation > Couleurs**, et la fenêtre le lui dit.
- Les captures sont `theme-sombre.jpg` et `theme-clair.jpg`, dans `InstallationPCData/exemples`, au format 16:9. Sans elles, la question est posée sans aperçu.
