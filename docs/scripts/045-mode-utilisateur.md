# 045-mode-utilisateur : Configurer mon poste

Phase 4, script [`InstallationPCData/scripts/phase4/045-mode-utilisateur.ps1`](../../InstallationPCData/scripts/phase4/045-mode-utilisateur.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Ouvre le [mode utilisateur](../DOCUMENTATION.md#mode-utilisateur) à la première session de chaque nouvel utilisateur du PC, avec un raccourci dans le dossier Démarrage du profil Default.

- Le programme supprime ce raccourci chez l'utilisateur dès l'ouverture : elle n'a lieu qu'une fois, même s'il ferme avant la fin. Il retrouve ensuite **Configurer mon poste** dans le menu Démarrer.
- Cette première fois, la fenêtre guide l'utilisateur pas à pas (argument `-PremiereSession` du raccourci). Lancée à la main, elle montre toutes les images.
- Pour un administrateur du PC, rien ne s'ouvre tout seul.
- Un utilisateur qui a déjà un profil sur le PC a seulement le raccourci du menu Démarrer.
- L'étape retire aussi les stratégies qui bloquaient [Windows à la une](utilisateur-010-fond-ecran.md) sur les PC déjà préparés.
- L'étape peut être relancée sans risque.
