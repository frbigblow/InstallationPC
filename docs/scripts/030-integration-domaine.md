# 030-integration-domaine : Entrée dans le domaine

Phase 2, script [`InstallationPCData/scripts/phase2/030-integration-domaine.ps1`](../../InstallationPCData/scripts/phase2/030-integration-domaine.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Joint le PC au domaine avec le compte administrateur du domaine saisi au lancement, écrit son numéro de série dans l'AD, puis demande un redémarrage.

## Au début de la phase
L'étape cherche le nom du PC dans l'AD :

| Résultat | Suite |
|---|---|
| Nom libre | Un menu déroulant demande l'OU où ranger le PC |
| Nom déjà présent, pour ce PC (réinstallation) | Pas de question. Son objet est repris et reste dans son OU |
| Nom déjà présent, pour un autre PC ou sans pouvoir le savoir | Avertissement rouge. **Reprendre quand même** confirme, avec le risque de couper l'autre PC du domaine. **Annuler** ne démarre rien |
| Domaine injoignable | Erreur bloquante |
| Compte ou mot de passe refusé | Le programme le redemande une fois |

Fenêtre fermée : la phase ne démarre pas. Étape relancée seule : erreur bloquante, rien n'est changé.

Le PC est reconnu comme dans [`040-hostname`](040-hostname.md), par son numéro de série ou l'identifiant de sa carte mère.

## Choix de l'OU
Le menu contient, dans l'ordre :
1. L'emplacement par défaut des nouveaux ordinateurs dans l'AD, `Computers` si personne ne l'a changé.
2. Les OU de `reglages.json`, chacune suivie de toutes ses sous-OU, lues dans l'AD à chaque fois.

La première OU de `reglages.json` est sélectionnée au départ, sinon l'emplacement par défaut. S'il n'y a qu'un emplacement possible, la question n'est pas posée.

```json
{
  "Domaine": {
    "Nom": "exemple.local",
    "OU": ["OU=Ordinateurs", "OU=Portables,OU=Paris"]
  }
}
```

- `Nom` : domaine déjà écrit dans la fenêtre des identifiants, au lancement. Il reste modifiable. Vide : rien n'est proposé.
- Mettre seulement l'OU de départ : ses sous-OU apparaissent toutes seules.
- Une sous-OU s'écrit **avant** l'OU qui la contient. La fin du chemin (`DC=exemple,DC=local`) est facultative.
- Le chemin exact se lit dans « Utilisateurs et ordinateurs Active Directory » : menu Affichage, **Fonctionnalités avancées**, puis propriétés de l'OU, onglet **Éditeur d'attributs**, `distinguishedName`.
- Une OU introuvable est signalée dans la fenêtre et dans le journal.
- `Computers` n'est pas une OU : on ne peut pas y créer de sous-OU.

## Pendant la phase
1. Cherche encore une fois le nom dans l'AD. Si la situation a changé depuis la question, l'étape s'arrête ; la relancer repose la question.
2. Joint le PC au domaine. Windows ajoute alors les admins du domaine aux administrateurs du PC.
3. Écrit le numéro de série dans l'attribut `serialNumber` de l'ordinateur, à la place de l'ancien. Un échec est un simple avertissement. Sans numéro de série valable, rien n'est écrit.
4. Demande un redémarrage. **Ouvrir ensuite la session Windows avec le compte administrateur du domaine** : elle ne s'ouvre pas toute seule. La phase 3 se fait dans cette session.

Cette étape doit rester la dernière de la phase 2.

## Cas particuliers
- **PC déjà dans ce domaine :** le numéro de série est écrit, sans question ni redémarrage.
- **PC dans un autre domaine :** erreur bloquante, rien n'est changé.
- **Nouveau nom pas encore appliqué :** erreur bloquante, redémarrer d'abord.
- **Reprise refusée (code 2732) :** Windows refuse de reprendre un ordinateur créé par un compte qui n'est pas administrateur du domaine ([règle de Microsoft](https://support.microsoft.com/help/5020276)). Supprimer l'ordinateur dans l'AD s'il ne sert plus, ou changer le nom du PC.
- L'étape ne supprime et ne déplace jamais rien dans l'AD.
- Si le compte n'est pas membre des admins du domaine, il doit être ajouté aux administrateurs du PC, par exemple par une stratégie de groupe. Sinon la phase 3 le refusera.
- Le détail d'une erreur de Windows est dans `C:\Windows\debug\netsetup.log`.

## Revenir en arrière
Dans PowerShell en administrateur, depuis la session de l'administrateur local :

```powershell
Remove-Computer -UnjoinDomainCredential (Get-Credential) -Restart
```

L'ordinateur reste dans l'AD, désactivé.
