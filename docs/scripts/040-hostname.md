# 040-hostname : Nom du PC

Phase 1, script [`InstallationPCData/scripts/phase1/040-hostname.ps1`](../../InstallationPCData/scripts/phase1/040-hostname.ps1). [Retour à la documentation](../DOCUMENTATION.md)

Au début de la phase, ouvre une fenêtre avec un seul champ et cherche le nom dans le domaine. Le PC est renommé plus tard, au tour de l'étape, qui demande ensuite un redémarrage. Il n'y a pas de mode liste.

- Le champ contient déjà le préfixe et le suffixe, avec le curseur entre les deux. Tout reste modifiable.
- Le préfixe et le suffixe viennent de `reglages.json` (voir [Réglages](../DOCUMENTATION.md#réglages)).
- **Renommer** est grisé tant que le nom n'est pas valide : 15 caractères au maximum, lettres sans accent, chiffres et tirets, pas de tiret au début ni à la fin, au moins une lettre.
- **Renommer** cherche d'abord le nom dans le domaine, avec le compte administrateur du domaine saisi au lancement :

| Résultat | Suite |
|---|---|
| Nom libre | Le nom est accepté |
| Nom déjà présent, pour ce PC (réinstallation) | Le nom est accepté, noté dans le journal |
| Nom déjà présent, pour un autre PC | Avertissement. **Oui** renomme quand même, avec le risque de couper l'autre PC du domaine |
| Nom déjà présent, impossible de savoir | Avertissement avec l'emplacement, la description et la dernière connexion. **Oui** renomme quand même |
| Recherche impossible (domaine injoignable, compte refusé) | Avertissement avec la raison. **Oui** renomme sans vérification |

- Le PC est reconnu par son numéro de série (`serialNumber` ou description de l'ordinateur dans l'AD) ou par l'identifiant de sa carte mère (`netbootGUID`). **Windows ne remplit pas ces champs lui-même** : s'ils sont vides, l'étape ne peut pas savoir. [`030-integration-domaine`](030-integration-domaine.md) écrit le numéro de série dans l'AD : le PC sera reconnu à la réinstallation suivante.
- La date de dernière connexion donnée par le domaine peut avoir jusqu'à deux semaines de retard.
- **Garder le nom actuel** ne change rien. Si un autre nom attend déjà le redémarrage, ce changement est annulé.
- PC déjà dans un domaine : pas de question, et un avertissement au tour de l'étape. Rien n'est changé.
- Fenêtre fermée sans choix : la phase ne démarre pas. Étape relancée seule : erreur bloquante, rien n'est changé.
- Si Windows refuse le nom, relancer l'étape le redemande.
- Le nom change au prochain redémarrage.
