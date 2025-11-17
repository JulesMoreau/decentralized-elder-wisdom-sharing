;; Wisdom Preservation System
;; Manages elder wisdom documentation and digital preservation systems

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-elder (err u105))
(define-constant err-mentorship-full (err u106))
(define-constant err-already-verified (err u107))

;; Data Variables
(define-data-var wisdom-entry-nonce uint u0)
(define-data-var elder-nonce uint u0)
(define-data-var mentorship-nonce uint u0)
(define-data-var min-verification-threshold uint u3)

;; Data Maps
(define-map elders
    principal
    {
        name: (string-ascii 100),
        expertise-area: (string-ascii 200),
        registered-at: uint,
        total-wisdom-entries: uint,
        active-mentorships: uint,
        verified: bool
    }
)

(define-map wisdom-entries
    uint
    {
        elder: principal,
        title: (string-ascii 200),
        category: (string-ascii 50),
        content-hash: (string-ascii 64),
        created-at: uint,
        verification-count: uint,
        verified: bool,
        view-count: uint
    }
)

(define-map mentorship-programs
    uint
    {
        elder: principal,
        learner: principal,
        topic: (string-ascii 200),
        status: (string-ascii 20),
        started-at: uint,
        completed-at: (optional uint),
        sessions-completed: uint
    }
)

(define-map wisdom-verifications
    {entry-id: uint, verifier: principal}
    {verified-at: uint, rating: uint}
)

(define-map elder-followers
    {elder: principal, follower: principal}
    {followed-at: uint}
)

(define-map cultural-archives
    uint
    {
        title: (string-ascii 200),
        culture: (string-ascii 100),
        curator: principal,
        entry-count: uint,
        created-at: uint
    }
)

(define-map archive-entries
    {archive-id: uint, entry-id: uint}
    bool
)

;; Read-only functions
(define-read-only (get-elder (elder-address principal))
    (map-get? elders elder-address)
)

(define-read-only (get-wisdom-entry (entry-id uint))
    (map-get? wisdom-entries entry-id)
)

(define-read-only (get-mentorship (mentorship-id uint))
    (map-get? mentorship-programs mentorship-id)
)

(define-read-only (get-verification (entry-id uint) (verifier principal))
    (map-get? wisdom-verifications {entry-id: entry-id, verifier: verifier})
)

(define-read-only (is-following (elder principal) (follower principal))
    (is-some (map-get? elder-followers {elder: elder, follower: follower}))
)

(define-read-only (get-wisdom-entry-nonce)
    (ok (var-get wisdom-entry-nonce))
)

(define-read-only (get-elder-nonce)
    (ok (var-get elder-nonce))
)

(define-read-only (get-mentorship-nonce)
    (ok (var-get mentorship-nonce))
)

(define-read-only (get-cultural-archive (archive-id uint))
    (map-get? cultural-archives archive-id)
)

(define-read-only (is-entry-in-archive (archive-id uint) (entry-id uint))
    (default-to false (map-get? archive-entries {archive-id: archive-id, entry-id: entry-id}))
)

;; Public functions

;; Register as an elder/wisdom keeper
(define-public (register-elder (name (string-ascii 100)) (expertise-area (string-ascii 200)))
    (let
        (
            (caller tx-sender)
            (existing-elder (map-get? elders caller))
        )
        (asserts! (is-none existing-elder) err-already-exists)
        (asserts! (> (len name) u0) err-invalid-input)
        (asserts! (> (len expertise-area) u0) err-invalid-input)
        
        (map-set elders caller {
            name: name,
            expertise-area: expertise-area,
            registered-at: stacks-block-height,
            total-wisdom-entries: u0,
            active-mentorships: u0,
            verified: false
        })
        (var-set elder-nonce (+ (var-get elder-nonce) u1))
        (ok true)
    )
)

;; Submit a wisdom entry
(define-public (submit-wisdom-entry 
    (title (string-ascii 200)) 
    (category (string-ascii 50)) 
    (content-hash (string-ascii 64)))
    (let
        (
            (caller tx-sender)
            (elder-data (unwrap! (map-get? elders caller) err-not-elder))
            (entry-id (var-get wisdom-entry-nonce))
        )
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (> (len category) u0) err-invalid-input)
        (asserts! (> (len content-hash) u0) err-invalid-input)
        
        (map-set wisdom-entries entry-id {
            elder: caller,
            title: title,
            category: category,
            content-hash: content-hash,
            created-at: stacks-block-height,
            verification-count: u0,
            verified: false,
            view-count: u0
        })
        
        (map-set elders caller 
            (merge elder-data {total-wisdom-entries: (+ (get total-wisdom-entries elder-data) u1)})
        )
        
        (var-set wisdom-entry-nonce (+ entry-id u1))
        (ok entry-id)
    )
)

;; Create a mentorship program
(define-public (create-mentorship (elder principal) (topic (string-ascii 200)))
    (let
        (
            (caller tx-sender)
            (elder-data (unwrap! (map-get? elders elder) err-not-elder))
            (mentorship-id (var-get mentorship-nonce))
        )
        (asserts! (not (is-eq caller elder)) err-invalid-input)
        (asserts! (> (len topic) u0) err-invalid-input)
        (asserts! (< (get active-mentorships elder-data) u5) err-mentorship-full)
        
        (map-set mentorship-programs mentorship-id {
            elder: elder,
            learner: caller,
            topic: topic,
            status: "pending",
            started-at: stacks-block-height,
            completed-at: none,
            sessions-completed: u0
        })
        
        (map-set elders elder 
            (merge elder-data {active-mentorships: (+ (get active-mentorships elder-data) u1)})
        )
        
        (var-set mentorship-nonce (+ mentorship-id u1))
        (ok mentorship-id)
    )
)

;; Accept mentorship request (elder only)
(define-public (accept-mentorship (mentorship-id uint))
    (let
        (
            (mentorship-data (unwrap! (map-get? mentorship-programs mentorship-id) err-not-found))
            (caller tx-sender)
        )
        (asserts! (is-eq caller (get elder mentorship-data)) err-unauthorized)
        (asserts! (is-eq (get status mentorship-data) "pending") err-invalid-input)
        
        (map-set mentorship-programs mentorship-id 
            (merge mentorship-data {status: "active"})
        )
        (ok true)
    )
)

;; Complete mentorship session
(define-public (complete-session (mentorship-id uint))
    (let
        (
            (mentorship-data (unwrap! (map-get? mentorship-programs mentorship-id) err-not-found))
            (caller tx-sender)
        )
        (asserts! 
            (or (is-eq caller (get elder mentorship-data)) 
                (is-eq caller (get learner mentorship-data))) 
            err-unauthorized
        )
        (asserts! (is-eq (get status mentorship-data) "active") err-invalid-input)
        
        (map-set mentorship-programs mentorship-id 
            (merge mentorship-data {
                sessions-completed: (+ (get sessions-completed mentorship-data) u1)
            })
        )
        (ok true)
    )
)

;; Verify wisdom entry
(define-public (verify-wisdom-entry (entry-id uint) (rating uint))
    (let
        (
            (caller tx-sender)
            (entry-data (unwrap! (map-get? wisdom-entries entry-id) err-not-found))
            (existing-verification (map-get? wisdom-verifications {entry-id: entry-id, verifier: caller}))
        )
        (asserts! (is-none existing-verification) err-already-verified)
        (asserts! (not (is-eq caller (get elder entry-data))) err-unauthorized)
        (asserts! (<= rating u5) err-invalid-input)
        (asserts! (>= rating u1) err-invalid-input)
        
        (map-set wisdom-verifications 
            {entry-id: entry-id, verifier: caller}
            {verified-at: stacks-block-height, rating: rating}
        )
        
        (let
            ((new-verification-count (+ (get verification-count entry-data) u1)))
            (map-set wisdom-entries entry-id 
                (merge entry-data {
                    verification-count: new-verification-count,
                    verified: (>= new-verification-count (var-get min-verification-threshold))
                })
            )
        )
        (ok true)
    )
)

;; Follow an elder
(define-public (follow-elder (elder principal))
    (let
        (
            (caller tx-sender)
            (elder-data (unwrap! (map-get? elders elder) err-not-elder))
        )
        (asserts! (not (is-eq caller elder)) err-invalid-input)
        (asserts! (is-none (map-get? elder-followers {elder: elder, follower: caller})) err-already-exists)
        
        (map-set elder-followers 
            {elder: elder, follower: caller}
            {followed-at: stacks-block-height}
        )
        (ok true)
    )
)

;; Increment view count for wisdom entry
(define-public (view-wisdom-entry (entry-id uint))
    (let
        (
            (entry-data (unwrap! (map-get? wisdom-entries entry-id) err-not-found))
        )
        (map-set wisdom-entries entry-id 
            (merge entry-data {view-count: (+ (get view-count entry-data) u1)})
        )
        (ok true)
    )
)

;; Create cultural archive
(define-public (create-cultural-archive (title (string-ascii 200)) (culture (string-ascii 100)))
    (let
        (
            (caller tx-sender)
            (archive-id (var-get wisdom-entry-nonce))
        )
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (> (len culture) u0) err-invalid-input)
        
        (map-set cultural-archives archive-id {
            title: title,
            culture: culture,
            curator: caller,
            entry-count: u0,
            created-at: stacks-block-height
        })
        (ok archive-id)
    )
)

;; Add entry to cultural archive
(define-public (add-entry-to-archive (archive-id uint) (entry-id uint))
    (let
        (
            (caller tx-sender)
            (archive-data (unwrap! (map-get? cultural-archives archive-id) err-not-found))
            (entry-data (unwrap! (map-get? wisdom-entries entry-id) err-not-found))
        )
        (asserts! (is-eq caller (get curator archive-data)) err-unauthorized)
        (asserts! (is-none (map-get? archive-entries {archive-id: archive-id, entry-id: entry-id})) err-already-exists)
        
        (map-set archive-entries {archive-id: archive-id, entry-id: entry-id} true)
        (map-set cultural-archives archive-id 
            (merge archive-data {entry-count: (+ (get entry-count archive-data) u1)})
        )
        (ok true)
    )
)

;; Update verification threshold (owner only)
(define-public (update-verification-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-threshold u0) err-invalid-input)
        (var-set min-verification-threshold new-threshold)
        (ok true)
    )
)

