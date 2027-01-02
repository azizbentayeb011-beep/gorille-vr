# Brainrot Clicker (jeu Roblox)

Un jeu facile : tu tapes le brainrot pour gagner des pieces, tu achetes des brainrots
qui rapportent tout seuls, et tu fais des **rebirth** pour tout gagner plus vite.

10 brainrots : Patapouf, Nouilleur, Banane Turbo, Croco Fusee, Cappuccino Fou,
Requin Basket, Ananas Ninja, Gnome Boom, Licorne Diesel, Boss Fromage.

## Essayer sans Roblox

`essai/index.html` est un autre jeu, **Vole le Brainrot** : une version en 3D qui se
joue dans le navigateur (PC et telephone), contre 5 bots. On achete des brainrots sur
le tapis, on les pose dans sa base, et on vole ceux des autres.

## Ce qu'il te faut

Un **PC ou un Mac** avec **Roblox Studio** (gratuit, sur https://create.roblox.com).
Roblox Studio n'existe pas sur Quest ni sur telephone, il faut donc un ordinateur
pour construire le jeu. Une fois le jeu publie, tu pourras y **jouer** sur ton Quest
ou ton telephone.

## Installation (5 minutes)

1. Ouvre **Roblox Studio** et cree un nouveau jeu (modele **Baseplate**).
2. Dans la fenetre **Explorer** (a droite), trouve **ServerScriptService**.
   - Clic droit dessus -> **Insert Object** -> **Script**.
   - Efface ce qu'il y a dedans et colle tout `ServerScriptService/BrainrotServer.server.lua`.
3. Trouve **StarterGui** dans l'Explorer.
   - Clic droit dessus -> **Insert Object** -> **LocalScript**.
   - Efface ce qu'il y a dedans et colle tout `StarterGui/BrainrotClient.client.lua`.
4. Appuie sur **Play** (le gros bouton en haut) pour tester.

## Pour que la sauvegarde marche

La progression est sauvee avec les DataStores. En test dans Studio :
- Menu **File** -> **Game Settings** -> **Security** -> active
  **Enable Studio Access to API Services**.
- Pour jouer en dehors de Studio, il faut d'abord **publier** le jeu
  (menu **File** -> **Publish to Roblox**).

## Changer le jeu

- Les brainrots, leurs prix et leurs gains sont dans la table `SHOP`, en haut du
  script serveur. Tu peux en ajouter : copie une ligne et change `Id`, `Name`,
  `Price`, `Income`. (Garde le meme `Id` nulle part ailleurs.)
- Le cout monte de 15% a chaque exemplaire achete.
- Un rebirth remet les pieces et les brainrots a zero, mais multiplie tous les
  gains (x1.25 par rebirth).

## Note

Ce code n'a pas encore ete lance dans Roblox Studio (je n'ai pas Roblox ici),
mais la syntaxe des deux scripts est verifiee. Si quelque chose ne marche pas,
dis-moi le message rouge affiche dans la barre **Output** de Studio.
