# controle-final : Contrôle final

Fin de la phase 4, script [`InstallationPCData/scripts/controle-final.ps1`](../../InstallationPCData/scripts/controle-final.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Le programme le lance toujours après la dernière étape de la phase 4, même si cette phase est sautée, quels que soient les numéros des étapes. Il apparaît dans la liste comme une étape, avec sa case.

**Lecture seule :** il ne corrige rien. Un point à vérifier donne un avertissement, jamais un blocage.

## Ce qui est contrôlé
| Contrôle | À vérifier si |
|---|---|
| Activation | Windows n'est pas activé |
| Redémarrage | Windows attend un redémarrage |
| Domaine | Le PC n'est dans aucun domaine, ou la liaison avec le domaine ne répond pas |
| Antivirus | Aucun antivirus actif dans la Sécurité Windows, ou signatures pas à jour. Tous les fabricants comptent, Defender compris |
| Logiciels | Un logiciel choisi au début de la phase 3 n'est pas installé |
| Pilotes | Un périphérique est sans pilote ou en erreur |

- Une phase sautée est notée dans **Étapes à revoir**. Sans phase 2, l'absence de domaine n'est plus un point à vérifier. Sans phase 3, les logiciels ne sont pas contrôlés.
- Un logiciel de `010-logiciels-installateurs` est cherché avec sa `Detection` de `reglages.json`. Sans `Detection`, il est noté « non vérifiable », sans avertissement.
- Un logiciel de `015-logiciels-winget` est cherché par son nom, puis avec winget.

## Compte rendu
Une page par PC : `InstallationPCData\compte-rendu\NOM-DU-PC_NUMERO-DE-SERIE.html`. Elle contient le nom, le numéro de série, le modèle, la version de Windows, les contrôles, et les étapes en avertissement, en erreur, marquées faites ou pas faites. Aucun mot de passe ni clé n'y est écrit.

- À la fin de la phase 4, le programme propose de l'ouvrir.
- Ensuite : sélectionner **Contrôle final** dans la liste, puis **Journaux**, ou double-cliquer dessus.
- **Relancer l'étape** refait le contrôle et remplace le compte rendu.

Pour en garder une copie ailleurs, par exemple sur un partage réseau, ajouter dans le `reglages.json` placé à côté du programme :

```json
{ "CompteRendu": { "Dossier": "\\\\serveur\\partage\\comptes-rendus" } }
```

Le compte de la session doit pouvoir y écrire. Si la copie échoue, c'est un point à vérifier, et le compte rendu reste sur le PC.
