using UnityEngine;

// ============================================================
//  DEPLACEMENT FACON GORILLA TAG (pour la VR)
//  Tu pousses le sol et les murs avec tes mains, tu gardes ton
//  elan, et il n'y a AUCUN joystick.
//
//  Ou le mettre : sur le "XR Origin" (l'objet du casque qui bouge).
//  Ensuite, glisse la Camera dans "Head", et les deux controleurs
//  dans "Left Hand" et "Right Hand" dans l'Inspector.
// ============================================================
[RequireComponent(typeof(Rigidbody))]
public class GorillaLocomotion : MonoBehaviour
{
    [Header("Glisse ici les objets du casque")]
    public Transform head;       // la Main Camera (la tete)
    public Transform leftHand;   // le controleur gauche
    public Transform rightHand;  // le controleur droit

    [Header("Reglages")]
    public LayerMask surfaces = ~0;   // ce que les mains peuvent pousser (sol, murs...)
    public float handRadius = 0.06f;  // taille de la "main" qui touche
    public float bodyRadius = 0.25f;  // taille du corps (pour buter contre les murs)
    public float maxSpeed = 12f;      // vitesse maximum quand tu pousses fort

    private Rigidbody body;
    private SphereCollider bodyCollider;
    private bool leftTouching, rightTouching;
    private Vector3 lastLeftLocal, lastRightLocal;

    private void Start()
    {
        body = GetComponent<Rigidbody>();
        body.useGravity = true;
        body.constraints = RigidbodyConstraints.FreezeRotation; // le corps ne tourne pas tout seul
        body.interpolation = RigidbodyInterpolation.Interpolate;
        body.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;

        // un collider rond colle au corps, pour ne pas traverser les murs
        bodyCollider = gameObject.AddComponent<SphereCollider>();
        bodyCollider.radius = bodyRadius;
    }

    private void FixedUpdate()
    {
        if (head == null || leftHand == null || rightHand == null) return;

        // le corps suit la tete : les murs t'arretent la ou est ta tete
        bodyCollider.center = transform.InverseTransformPoint(head.position);

        Vector3 move = Vector3.zero;
        int pushing = 0;
        Hand(leftHand, ref leftTouching, ref lastLeftLocal, ref move, ref pushing);
        Hand(rightHand, ref rightTouching, ref lastRightLocal, ref move, ref pushing);

        if (pushing > 0)
        {
            // la main pousse => le corps part dans l'autre sens, et garde l'elan
            Vector3 velocity = move / Time.fixedDeltaTime;
            body.velocity = Vector3.ClampMagnitude(velocity, maxSpeed);
        }
        // si aucune main ne touche : la gravite et l'elan font le reste tout seuls
    }

    // Regarde une main : si elle touche une surface et bouge, elle pousse le corps.
    private void Hand(Transform hand, ref bool wasTouching, ref Vector3 lastLocal, ref Vector3 move, ref int pushing)
    {
        bool touching = Physics.CheckSphere(hand.position, handRadius, surfaces, QueryTriggerInteraction.Ignore);

        // position de la main PAR RAPPORT au corps (pour ne pas compter le mouvement du corps lui-meme)
        Vector3 local = transform.InverseTransformPoint(hand.position);

        if (touching)
        {
            if (wasTouching)
            {
                Vector3 deltaLocal = lastLocal - local;        // de combien ta vraie main a bouge
                move += transform.TransformVector(deltaLocal);  // le corps part dans l'autre sens
                pushing++;
            }
            wasTouching = true;
        }
        else
        {
            wasTouching = false;
        }

        lastLocal = local;
    }
}
