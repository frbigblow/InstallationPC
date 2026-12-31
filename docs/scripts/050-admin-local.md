# 050-admin-local : Compte administrateur local

Phase 1, script [`InstallationPCData/scripts/phase1/050-admin-local.ps1`](../../InstallationPCData/scripts/phase1/050-admin-local.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Active le compte Administrateur intégré de Windows et lui met le mot de passe saisi au lancement. La phase 2 se fait dans la session de ce compte.

- Le compte est trouvé par son SID, qui finit par `-500`. Son nom peut donc changer selon la langue de Windows.
- Au début de la phase, une fenêtre montre le compte et le mot de passe en clair, pour le valider. Il est appliqué plus tard, au tour de l'étape. Vérifier que personne d'autre ne regarde l'écran.

| Choix | Suite |
|---|---|
| **Valider** | Au tour de l'étape, le mot de passe est mis, sans date d'expiration, puis le compte est activé. L'étape vérifie que Windows accepte ce mot de passe, puis demande un redémarrage |
| **Corriger** | Rien n'est changé. Le programme redemande le mot de passe ; cliquer ensuite sur **Démarrer** pour le valider |
| Fenêtre fermée | Rien n'est changé et la phase ne démarre pas. Étape relancée seule : erreur bloquante |

- Le mot de passe se change aussi dans Paramètres, **Options de préparation**, **Identifiants**.
- Si Windows refuse le mot de passe (trop court, trop simple selon les stratégies du PC), l'erreur est bloquante et l'état actif ou désactivé du compte ne change pas.
- Le mot de passe n'est jamais écrit dans le journal. La fenêtre ne le montre qu'une fois, même après une relance. Elle revient seulement s'il a été changé, ou si l'étape, déjà terminée, est relancée.
- **Abandonner** n'annule pas le changement.

## Ouverture automatique de la session
Une fois le mot de passe appliqué, le PC redémarre et ouvre seul la session Administrateur, **une seule fois**. Le programme s'ouvre alors ; cliquer sur **Démarrer** pour lancer la phase 2.

- Le mot de passe est gardé dans un secret chiffré de Windows (LSA), pas en clair dans le registre. Un administrateur du PC peut le déchiffrer.
- La première étape de la phase 2, [`010-fin-connexion-auto`](010-fin-connexion-auto.md), efface ce mot de passe et remet les réglages de connexion.
- La session s'ouvre même si personne n'est devant le PC.
- Si elle ne s'ouvre pas, taper le mot de passe : la suite est la même. Un message affiché avant la connexion, par exemple, bloque l'ouverture automatique ; l'étape le signale par un avertissement.
- Pas d'ouverture automatique ni de redémarrage si la session Administrateur est déjà ouverte ou si le PC est déjà dans un domaine.
- Cette étape doit rester la dernière de la phase 1, car le redémarrage change de session.

## Revenir en arrière
L'ancien mot de passe ne peut pas être retrouvé. Pour désactiver le compte, dans PowerShell en administrateur, depuis une autre session administrateur :

```powershell
Get-LocalUser | Where-Object { $_.SID.Value -like 'S-1-5-21-*-500' } | Disable-LocalUser
```
