// Reglages de la page de signature. A garder dans le meme dossier que la page.
// Modifier avec le Bloc-notes, enregistrer, puis recharger la page (F5).
// Ce qui suit // est un commentaire. Garder les guillemets, les virgules et les crochets.

const CONFIG = {

  // Mode sobre coche a l'ouverture, partie par partie. true = sans couleur, false = couleur de la societe
  "modeSobre": { "nom": true, "intitules": true, "separateurs": true },

  // Textes proposes a l'ouverture, modifiables dans la page
  "formule": "Cordialement,",
  "lien": "Groupe Exemple",
  "site": "https://exemple.fr/",

  // modeles : ceux que la societe a le droit d'utiliser. Un seul : [1]   Deux : [2, 4]   Aucun : [] retire la societe de la liste
  //   1 = logo a gauche, 2 = logo en haut, 3 = logo en haut, texte en colonne, 4 = compact (pour le groupe : frise de logos)
  // Le nom au debut de chaque ligne sert a la page : ne pas le changer.
  "societes": {
    "groupe":    { "nom": "Groupe Exemple", "modeles": [1, 2, 3, 4], "rue": "1 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-a": { "nom": "Société A",      "modeles": [1, 2, 3, 4], "rue": "2 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-b": { "nom": "Société B",      "modeles": [1, 2, 3, 4], "rue": "3 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-c": { "nom": "Société C",      "modeles": [1, 2, 3, 4], "rue": "4 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-d": { "nom": "Société D",      "modeles": [1, 2, 3, 4], "rue": "5 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-e": { "nom": "Société E",      "modeles": [1, 2, 3, 4], "rue": "6 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" },
    "societe-f": { "nom": "Société F",      "modeles": [1, 2, 3, 4], "rue": "7 rue de l'Exemple", "ville": "00000 Ville (FRANCE)" }
  }

};
