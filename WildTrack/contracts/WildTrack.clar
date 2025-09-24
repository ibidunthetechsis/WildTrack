;; WildTrack - Decentralized Safari Wildlife Conservation Protocol
;; A sophisticated smart contract system for managing evacuation protocols 
;; and resource allocation in wildlife conservation expeditions on the Stacks blockchain

;; Error codes
(define-constant ERR-ACCESS-DENIED (err u100))
(define-constant ERR-SAFARI-ALREADY-ACTIVE (err u101))
(define-constant ERR-SAFARI-NOT-FOUND (err u102))
(define-constant ERR-INVALID-RANGER (err u103))
(define-constant ERR-EVACUATION-INITIATED (err u104))
(define-constant ERR-INSUFFICIENT-SUPPLIES (err u105))
(define-constant ERR-INVALID-PATROL-DURATION (err u106))
(define-constant ERR-ZERO-ASSIGNMENT (err u107))
(define-constant ERR-INVALID-WARDEN (err u108))
(define-constant ERR-INVALID-EQUIPMENT-TYPE (err u109))
(define-constant ERR-INVALID-PATROL-LOG (err u110))
(define-constant ERR-INVALID-ASSIGNMENT-RATIO (err u111))

;; Constants for validation
(define-constant VALID-EQUIPMENT-TYPES (list 
    "TRACKING-GPS"
    "CAMERA-TRAPS"
    "MEDICAL-KITS"
    "RADIO-DEVICES"
    "SHELTER-TENTS"
    "WILDLIFE-DATA"
))

(define-constant MAX-ASSIGNMENT-RATIO u100)
(define-constant MIN-ASSIGNMENT-RATIO u1)
(define-constant MAX-PATROL-DURATION u31536000) ;; 365 days in seconds
(define-constant MIN-PATROL-DURATION u2592000) ;; 30 days in seconds

;; Data Maps - Core storage structures for WildTrack operations
(define-map wildtrack-safaris
    principal
    {
        patrolling: bool,
        safari-warden: principal,
        last-evacuation-check: uint,
        evacuation-initiated: bool,
        total-assignments: uint
    }
)

(define-map wildtrack-rangers
    { safari-leader: principal, ranger: principal }
    {
        equipment-assignment: uint,
        equipment-type: (string-ascii 13),
        patrol-log: (optional (string-utf8 256))
    }
)

(define-map wildtrack-leader-metrics
    principal
    {
        last-basecamp-contact: uint,
        patrol-rotation: uint
    }
)

;; Define data variables
(define-data-var wildlife-rescue principal tx-sender)
(define-data-var minimum-patrol-rotation uint MIN-PATROL-DURATION)
(define-data-var maximum-patrol-rotation uint MAX-PATROL-DURATION)

;; Private validation functions
(define-private (validate-patrol-log (log (optional (string-utf8 256))))
    (match log
        patrol-entry (and 
            (is-some log)
            (< (len patrol-entry) u256)
            (> (len patrol-entry) u0)
            (not (is-eq patrol-entry u""))
        )
        true
    )
)

(define-private (validate-equipment-type (equipment (string-ascii 13)))
    (and
        (not (is-eq equipment ""))
        (is-some (index-of VALID-EQUIPMENT-TYPES equipment))
    )
)

(define-private (validate-assignment-ratio (assignment uint))
    (and 
        (>= assignment MIN-ASSIGNMENT-RATIO)
        (<= assignment MAX-ASSIGNMENT-RATIO)
    )
)

(define-private (validate-patrol-duration (patrol uint))
    (and 
        (>= patrol MIN-PATROL-DURATION)
        (<= patrol MAX-PATROL-DURATION)
        (> patrol u0)
    )
)

(define-private (sanitize-log (input (string-utf8 256)))
    (let 
        (
            (default-log u"INVALID")
        )
        (if (> (len input) u0)
            input
            default-log
        )
    )
)

(define-private (sanitize-patrol (patrol uint))
    (if (and (>= patrol MIN-PATROL-DURATION) (<= patrol MAX-PATROL-DURATION))
        patrol
        MIN-PATROL-DURATION
    )
)

(define-private (sanitize-assignment (assignment uint))
    (if (and (>= assignment MIN-ASSIGNMENT-RATIO) (<= assignment MAX-ASSIGNMENT-RATIO))
        assignment
        MIN-ASSIGNMENT-RATIO
    )
)

;; Public functions - Core WildTrack functionality

;; Launch new safari expedition with WildTrack protocol
(define-public (launch-safari (safari-warden principal))
    (let
        (
            (leader tx-sender)
        )
        (asserts! (not (is-eq safari-warden leader)) ERR-INVALID-WARDEN)
        (asserts! (is-none (map-get? wildtrack-safaris leader)) ERR-SAFARI-ALREADY-ACTIVE)
        (ok (map-set wildtrack-safaris
            leader
            {
                patrolling: true,
                safari-warden: safari-warden,
                last-evacuation-check: block-height,
                evacuation-initiated: false,
                total-assignments: u0
            }
        ))
    )
)

;; Assign safari ranger with comprehensive input validation
(define-public (assign-ranger (ranger principal) (assignment uint) (equipment (string-ascii 13)) (log (optional (string-utf8 256))))
    (let
        (
            (leader tx-sender)
            (safari-data (unwrap! (map-get? wildtrack-safaris leader) ERR-SAFARI-NOT-FOUND))
            (current-ranger-data (map-get? wildtrack-rangers { safari-leader: leader, ranger: ranger }))
            (current-assignment (default-to u0 (get equipment-assignment current-ranger-data)))
            (sanitized-assignment (sanitize-assignment assignment))
            (is-valid-assignment (validate-assignment-ratio sanitized-assignment))
        )
        (asserts! (not (is-eq ranger leader)) ERR-INVALID-RANGER)
        (asserts! (not (get evacuation-initiated safari-data)) ERR-EVACUATION-INITIATED)
        (asserts! is-valid-assignment ERR-ZERO-ASSIGNMENT)
        (asserts! (validate-equipment-type equipment) ERR-INVALID-EQUIPMENT-TYPE)
        (asserts! (validate-patrol-log log) ERR-INVALID-PATROL-LOG)
        (asserts! (<= (- (+ (get total-assignments safari-data) sanitized-assignment) current-assignment) MAX-ASSIGNMENT-RATIO) ERR-INVALID-ASSIGNMENT-RATIO)
        
        ;; Update total assignments in safari
        (map-set wildtrack-safaris
            leader
            (merge safari-data { 
                total-assignments: (- (+ (get total-assignments safari-data) sanitized-assignment) current-assignment), 
                last-evacuation-check: block-height
            })
        )
        
        ;; Set ranger data
        (ok (map-set wildtrack-rangers
            { safari-leader: leader, ranger: ranger }
            {
                equipment-assignment: sanitized-assignment,
                equipment-type: equipment,
                patrol-log: log
            }
        ))
    )
)

;; Submit basecamp contact report with enhanced rotation validation
(define-public (submit-basecamp-report (optional-rotation (optional uint)))
    (let
        (
            (leader tx-sender)
            (current-time block-height)
            (raw-rotation (match optional-rotation
                rotation rotation
                (var-get minimum-patrol-rotation)
            ))
            (sanitized-rotation (sanitize-patrol raw-rotation))
        )
        (asserts! (validate-patrol-duration sanitized-rotation) ERR-INVALID-PATROL-DURATION)
        
        (ok (map-set wildtrack-leader-metrics
            leader
            {
                last-basecamp-contact: current-time,
                patrol-rotation: sanitized-rotation
            }
        ))
    )
)

;; Execute WildTrack evacuation protocol
(define-public (execute-evacuation-protocol (safari-leader principal))
    (let
        (
            (warden tx-sender)
            (safari-data (unwrap! (map-get? wildtrack-safaris safari-leader) ERR-SAFARI-NOT-FOUND))
            (metrics-data (unwrap! (map-get? wildtrack-leader-metrics safari-leader) ERR-SAFARI-NOT-FOUND))
        )
        (asserts! (is-eq warden (get safari-warden safari-data)) ERR-ACCESS-DENIED)
        (asserts! (get patrolling safari-data) ERR-ACCESS-DENIED)
        (asserts! (not (get evacuation-initiated safari-data)) ERR-EVACUATION-INITIATED)
        (asserts! (> block-height (+ (get last-basecamp-contact metrics-data) (get patrol-rotation metrics-data))) ERR-ACCESS-DENIED)
        (asserts! (> (get total-assignments safari-data) u0) ERR-INVALID-RANGER)
        
        (ok (map-set wildtrack-safaris
            safari-leader
            (merge safari-data { 
                evacuation-initiated: true,
                patrolling: false,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Return safari from WildTrack network
(define-public (return-safari)
    (let
        (
            (leader tx-sender)
            (safari-data (unwrap! (map-get? wildtrack-safaris leader) ERR-SAFARI-NOT-FOUND))
        )
        (asserts! (not (get evacuation-initiated safari-data)) ERR-EVACUATION-INITIATED)
        (ok (map-set wildtrack-safaris
            leader
            (merge safari-data { 
                patrolling: false,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Update safari warden in WildTrack system
(define-public (update-safari-warden (new-warden principal))
    (let
        (
            (leader tx-sender)
            (safari-data (unwrap! (map-get? wildtrack-safaris leader) ERR-SAFARI-NOT-FOUND))
        )
        (asserts! (not (is-eq new-warden leader)) ERR-INVALID-WARDEN)
        (asserts! (not (get evacuation-initiated safari-data)) ERR-EVACUATION-INITIATED)
        (ok (map-set wildtrack-safaris
            leader
            (merge safari-data { 
                safari-warden: new-warden,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Read-only functions - WildTrack data access

;; Get safari details from WildTrack registry
(define-read-only (get-safari (leader principal))
    (map-get? wildtrack-safaris leader)
)

;; Get ranger details from WildTrack system
(define-read-only (get-ranger (safari-leader principal) (ranger principal))
    (map-get? wildtrack-rangers { safari-leader: safari-leader, ranger: ranger })
)

;; Check if safari is patrolling in WildTrack network
(define-read-only (is-safari-patrolling (leader principal))
    (match (map-get? wildtrack-safaris leader)
        safari-data (and (get patrolling safari-data) (not (get evacuation-initiated safari-data)))
        false
    )
)

;; Get leader metrics from WildTrack monitoring
(define-read-only (get-leader-metrics (leader principal))
    (map-get? wildtrack-leader-metrics leader)
)

;; Get valid equipment types supported by WildTrack
(define-read-only (get-valid-equipment-types)
    VALID-EQUIPMENT-TYPES
)

;; Calculate time since last basecamp contact
(define-private (time-since-last-basecamp-contact (leader principal))
    (match (map-get? wildtrack-leader-metrics leader)
        metrics-data (- block-height  (get last-basecamp-contact metrics-data))
        u0
    )
)