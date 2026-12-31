# 010-fin-connexion-auto : Fin de l'ouverture automatique

Phase 2, script [`InstallationPCData/scripts/phase2/010-fin-connexion-auto.ps1`](../../InstallationPCData/scripts/phase2/010-fin-connexion-auto.ps1). [Retour à la documentation](../DOCUMENTATION.md)

L'étape [`050-admin-local`](050-admin-local.md) prépare l'ouverture automatique de la session Administrateur, pour un seul démarrage. Cette étape retire tout ce qui a servi à cela :

- Le mot de passe gardé par Windows est effacé.
- Les réglages de connexion reprennent les valeurs d'un Windows neuf : aucune ouverture automatique, aucun compte par défaut.

Aux démarrages suivants, Windows demande le mot de passe normalement.

- Si une ouverture automatique existait déjà avant la préparation, elle est retirée aussi.
- L'étape ne pose pas de question et ne redémarre pas le PC. Elle peut être relancée sans risque.
- **Phase 2 sautée :** si la phase 1 a été faite, l'étape passe quand même au début de la phase suivante.
- **Préparation arrêtée ou abandonnée après l'étape 050 :** cette étape n'a pas encore effacé le mot de passe, et **Abandonner** ne le fait pas. La sélectionner dans la phase 2, puis **Relancer l'étape**.
