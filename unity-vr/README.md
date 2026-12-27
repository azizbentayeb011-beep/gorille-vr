# Jeu VR facon Gorilla Tag (Unity)

Le deplacement : tu pousses le sol et les murs avec les mains, tu gardes ton elan,
pas de joystick. Fichier : `Assets/Scripts/GorillaLocomotion.cs`.

## Idee generale
- On part du modele VR d'Unity (il donne deja les mains et des objets a attraper).
- On enleve le deplacement au joystick du modele.
- On ajoute le script `GorillaLocomotion` sur le XR Origin.

## Branchements du script (dans l'Inspector)
- **Head** = la Main Camera (la tete)
- **Left Hand** = le controleur gauche
- **Right Hand** = le controleur droit
- **Surfaces** = les calques (layers) que les mains peuvent pousser (le sol, les murs)

## A savoir
- Il faut un **Rigidbody** sur le XR Origin (le script l'exige et le regle tout seul).
- Si le XR Origin a un **Character Controller**, il faut l'enlever (il se bat avec le Rigidbody).
- Le sol et les murs doivent avoir un **Collider** et etre sur un calque present dans **Surfaces**.
- Ecrit pour Unity 2022 (utilise `body.velocity`). Sur Unity 6, remplace par `body.linearVelocity`.

## Pas encore teste
Ce script n'a pas encore tourne dans Unity. On le branche ensemble pas a pas,
et on corrige ce que l'ecran **Console** d'Unity affiche en rouge.
