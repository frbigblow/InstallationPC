# 012-fond-ecran : Fond d'écran par défaut

Phase 4, script [`InstallationPCData/scripts/phase4/012-fond-ecran.ps1`](../../InstallationPCData/scripts/phase4/012-fond-ecran.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Donne aux nouveaux utilisateurs le fond d'écran de `reglages.json`, rubrique `Societes`, champ `FondEcran`. L'image est dans `InstallationPCData/fonds-ecran`. Chaque utilisateur prend ensuite celui de sa société avec [`010-fond-ecran`](utilisateur-010-fond-ecran.md).

- L'étape écrit un fichier `defaut.theme` à côté de l'image et l'indique dans le profil Default, avec la stratégie Windows « Charger un thème spécifique ». Elle ne sert qu'à la première session.
- Le thème garde le mode sombre de [`010-profil-default`](010-profil-default.md).
- **Les utilisateurs qui ont déjà un profil sur le PC ne changent pas.**
- Ne pas supprimer l'image ni `defaut.theme` du PC : Windows les lit à la première session.
- L'étape ne pose pas de question et peut être relancée sans risque.
