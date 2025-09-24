;; Guardian Selection Protocol
;; Privacy-preserving guardian selection and verification system for account recovery

;; Constants
(define-constant contract-owner tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-UNAUTHORIZED (err u103))
(define-constant ERR-INVALID-THRESHOLD (err u104))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u105))
(define-constant ERR-GUARDIAN-LIMIT-EXCEEDED (err u106))
(define-constant ERR-INVALID-COMMITMENT (err u107))
(define-constant ERR-COMMITMENT-EXPIRED (err u108))
(define-constant ERR-ALREADY-VERIFIED (err u109))
(define-constant ERR-VERIFICATION-FAILED (err u110))

;; Configuration constants
(define-constant MIN-GUARDIANS u3)
(define-constant MAX-GUARDIANS u10)
(define-constant MIN-REPUTATION u50)
(define-constant COMMITMENT-DURATION u144)
(define-constant VERIFICATION-WINDOW u1008)
(define-constant REPUTATION-DECAY-RATE u1)

;; Data structures
(define-map guardians
  { guardian: principal }
  {
    reputation: uint,
    verification-count: uint,
    last-activity: uint,
    is-active: bool,
    commitment-hash: (optional (buff 32)),
    commitment-block: uint,
    verification-status: (string-ascii 20)
  }
)

(define-map guardian-commitments
  { commitment-hash: (buff 32) }
  {
    guardian: principal,
    reveal-deadline: uint,
    is-revealed: bool,
    commitment-data: (optional (buff 256))
  }
)

(define-map user-guardian-sets
  { user: principal }
  {
    guardians: (list 10 principal),
    threshold: uint,
    created-at: uint,
    last-updated: uint,
    is-finalized: bool
  }
)

(define-map guardian-attestations
  { guardian: principal, user: principal }
  {
    attestation-hash: (buff 32),
    created-at: uint,
    is-valid: bool,
    reputation-impact: uint
  }
)

;; Data variables
(define-data-var total-guardians uint u0)
(define-data-var guardian-counter uint u0)
(define-data-var protocol-fee uint u1000)
(define-data-var verification-fee uint u5000)

;; Public functions

;; Guardian registration
(define-public (register-guardian (commitment-hash (buff 32)))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
  )
    (asserts! (is-none (map-get? guardians { guardian: caller })) ERR-ALREADY-EXISTS)
    (asserts! (> (len commitment-hash) u0) ERR-INVALID-COMMITMENT)
    
    ;; Store commitment
    (map-set guardian-commitments
      { commitment-hash: commitment-hash }
      {
        guardian: caller,
        reveal-deadline: (+ current-block COMMITMENT-DURATION),
        is-revealed: false,
        commitment-data: none
      }
    )
    
    ;; Initialize guardian
    (map-set guardians
      { guardian: caller }
      {
        reputation: u0,
        verification-count: u0,
        last-activity: current-block,
        is-active: false,
        commitment-hash: (some commitment-hash),
        commitment-block: current-block,
        verification-status: "pending"
      }
    )
    
    (var-set total-guardians (+ (var-get total-guardians) u1))
    (var-set guardian-counter (+ (var-get guardian-counter) u1))
    
    (ok true)
  )
)

;; Reveal commitment
(define-public (reveal-commitment (commitment-hash (buff 32)) (reveal-data (buff 256)) (nonce uint))
  (let (
    (commitment-info (unwrap! (map-get? guardian-commitments { commitment-hash: commitment-hash }) ERR-NOT-FOUND))
    (caller tx-sender)
    (current-block burn-block-height)
  )
    (asserts! (is-eq caller (get guardian commitment-info)) ERR-UNAUTHORIZED)
    (asserts! (<= current-block (get reveal-deadline commitment-info)) ERR-COMMITMENT-EXPIRED)
    (asserts! (not (get is-revealed commitment-info)) ERR-ALREADY-VERIFIED)
    
    ;; Update commitment
    (map-set guardian-commitments
      { commitment-hash: commitment-hash }
      (merge commitment-info {
        is-revealed: true,
        commitment-data: (some reveal-data)
      })
    )
    
    ;; Activate guardian
    (match (map-get? guardians { guardian: caller })
      guardian-data (
        (begin
          (map-set guardians
            { guardian: caller }
            (merge guardian-data {
              is-active: true,
              reputation: u100,
              verification-status: "verified",
              last-activity: current-block
            })
          )
          (ok true)
        )
      )
      (err ERR-NOT-FOUND)
    )
  )
)

;; Guardian verification
(define-public (verify-guardian (guardian principal) (attestation-hash (buff 32)))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (guardian-data (unwrap! (map-get? guardians { guardian: guardian }) ERR-NOT-FOUND))
  )
    (asserts! (get is-active guardian-data) ERR-UNAUTHORIZED)
    (asserts! (>= (get reputation guardian-data) MIN-REPUTATION) ERR-INSUFFICIENT-REPUTATION)
    
    ;; Record attestation
    (map-set guardian-attestations
      { guardian: guardian, user: caller }
      {
        attestation-hash: attestation-hash,
        created-at: current-block,
        is-valid: true,
        reputation-impact: u5
      }
    )
    
    ;; Update guardian reputation
    (map-set guardians
      { guardian: guardian }
      (merge guardian-data {
        reputation: (+ (get reputation guardian-data) u5),
        verification-count: (+ (get verification-count guardian-data) u1),
        last-activity: current-block
      })
    )
    
    (ok true)
  )
)

;; Create guardian set
(define-public (create-guardian-set (guardians-list (list 10 principal)) (threshold uint))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (guardian-count (len guardians-list))
  )
    (asserts! (>= guardian-count MIN-GUARDIANS) ERR-INVALID-THRESHOLD)
    (asserts! (<= guardian-count MAX-GUARDIANS) ERR-GUARDIAN-LIMIT-EXCEEDED)
    (asserts! (and (>= threshold u1) (<= threshold guardian-count)) ERR-INVALID-THRESHOLD)
    (asserts! (is-none (map-get? user-guardian-sets { user: caller })) ERR-ALREADY-EXISTS)
    
    ;; Verify all guardians
    (asserts! (verify-guardian-list guardians-list) ERR-INSUFFICIENT-REPUTATION)
    
    ;; Create guardian set
    (map-set user-guardian-sets
      { user: caller }
      {
        guardians: guardians-list,
        threshold: threshold,
        created-at: current-block,
        last-updated: current-block,
        is-finalized: false
      }
    )
    
    (ok true)
  )
)

;; Finalize guardian set
(define-public (finalize-guardian-set)
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (guardian-set (unwrap! (map-get? user-guardian-sets { user: caller }) ERR-NOT-FOUND))
  )
    (asserts! (not (get is-finalized guardian-set)) ERR-ALREADY-VERIFIED)
    (asserts! (>= (- current-block (get created-at guardian-set)) VERIFICATION-WINDOW) ERR-VERIFICATION-FAILED)
    
    ;; Finalize set
    (map-set user-guardian-sets
      { user: caller }
      (merge guardian-set {
        is-finalized: true,
        last-updated: current-block
      })
    )
    
    (ok true)
  )
)

;; Update reputation
(define-public (update-guardian-reputation (guardian principal) (reputation-change int))
  (let (
    (caller tx-sender)
    (guardian-data (unwrap! (map-get? guardians { guardian: guardian }) ERR-NOT-FOUND))
    (current-reputation (get reputation guardian-data))
    (new-reputation (if (> reputation-change 0)
                     (+ current-reputation (to-uint reputation-change))
                     (if (>= current-reputation (to-uint (- 0 reputation-change)))
                         (- current-reputation (to-uint (- 0 reputation-change)))
                         u0)))
  )
    (asserts! (is-eq caller contract-owner) ERR-OWNER-ONLY)
    
    ;; Update reputation
    (map-set guardians
      { guardian: guardian }
      (merge guardian-data {
        reputation: new-reputation,
        last-activity: burn-block-height
      })
    )
    
    (ok new-reputation)
  )
)

;; Private functions
(define-private (verify-guardian-list (guardians-list (list 10 principal)))
  (fold verify-single-guardian guardians-list true)
)

(define-private (verify-single-guardian (guardian principal) (acc bool))
  (if (not acc)
    false
    (match (map-get? guardians { guardian: guardian })
      guardian-data (and
                     (get is-active guardian-data)
                     (>= (get reputation guardian-data) MIN-REPUTATION)
                     (is-eq (get verification-status guardian-data) "verified"))
      false
    )
  )
)

(define-private (apply-reputation-decay (guardian principal))
  (match (map-get? guardians { guardian: guardian })
    guardian-data
    (let (
      (blocks-inactive (- burn-block-height (get last-activity guardian-data)))
      (decay-amount (* blocks-inactive REPUTATION-DECAY-RATE))
      (current-reputation (get reputation guardian-data))
      (new-reputation (if (>= current-reputation decay-amount)
                       (- current-reputation decay-amount)
                       u0))
    )
      (map-set guardians
        { guardian: guardian }
        (merge guardian-data { reputation: new-reputation })
      )
      new-reputation
    )
    u0
  )
)

;; Read-only functions
(define-read-only (get-guardian-info (guardian principal))
  (map-get? guardians { guardian: guardian })
)

(define-read-only (get-user-guardian-set (user principal))
  (map-get? user-guardian-sets { user: user })
)

(define-read-only (get-guardian-count)
  (var-get total-guardians)
)

(define-read-only (get-commitment-info (commitment-hash (buff 32)))
  (map-get? guardian-commitments { commitment-hash: commitment-hash })
)

(define-read-only (is-guardian-eligible (guardian principal))
  (match (map-get? guardians { guardian: guardian })
    guardian-data (and
                   (get is-active guardian-data)
                   (>= (get reputation guardian-data) MIN-REPUTATION)
                   (is-eq (get verification-status guardian-data) "verified"))
    false
  )
)

(define-read-only (get-attestation (guardian principal) (user principal))
  (map-get? guardian-attestations { guardian: guardian, user: user })
)

;; Administrative functions
(define-public (set-protocol-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set protocol-fee new-fee)
    (ok true)
  )
)

(define-public (set-verification-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set verification-fee new-fee)
    (ok true)
  )
)