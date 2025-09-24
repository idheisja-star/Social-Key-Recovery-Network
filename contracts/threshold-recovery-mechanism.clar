;; Threshold Recovery Mechanism
;; Multi-signature recovery requiring threshold guardian approval for account restoration

;; Constants
(define-constant contract-owner tx-sender)
(define-constant ERR-OWNER-ONLY (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-ALREADY-EXISTS (err u202))
(define-constant ERR-UNAUTHORIZED (err u203))
(define-constant ERR-INVALID-THRESHOLD (err u204))
(define-constant ERR-INSUFFICIENT-APPROVALS (err u205))
(define-constant ERR-RECOVERY-NOT-ACTIVE (err u206))
(define-constant ERR-RECOVERY-EXPIRED (err u207))
(define-constant ERR-ALREADY-APPROVED (err u208))
(define-constant ERR-ALREADY-EXECUTED (err u209))
(define-constant ERR-TIME-LOCK-ACTIVE (err u210))
(define-constant ERR-INVALID-SIGNATURE (err u211))
(define-constant ERR-GUARDIAN-NOT-ELIGIBLE (err u212))
(define-constant ERR-CHALLENGE-PERIOD-ACTIVE (err u213))

;; Configuration constants
(define-constant RECOVERY-DELAY u1008)
(define-constant CHALLENGE-PERIOD u144)
(define-constant MAX-RECOVERY-DURATION u4032)
(define-constant MIN-THRESHOLD u1)
(define-constant MAX-THRESHOLD u10)
(define-constant EMERGENCY-THRESHOLD-MULTIPLIER u2)

;; Data structures
(define-map recovery-requests
  { request-id: uint }
  {
    user: principal,
    new-address: principal,
    guardians: (list 10 principal),
    threshold: uint,
    approvals: (list 10 principal),
    created-at: uint,
    execution-block: uint,
    status: (string-ascii 20),
    recovery-hash: (buff 32),
    challenge-deadline: uint,
    is-emergency: bool
  }
)

(define-map guardian-approvals
  { request-id: uint, guardian: principal }
  {
    signature: (buff 65),
    timestamp: uint,
    approval-hash: (buff 32),
    is-valid: bool,
    verification-data: (optional (buff 256))
  }
)

(define-map recovery-challenges
  { request-id: uint, challenger: principal }
  {
    challenge-reason: (string-ascii 100),
    evidence-hash: (buff 32),
    created-at: uint,
    is-resolved: bool,
    resolution: (optional (string-ascii 50))
  }
)

(define-map user-recovery-configs
  { user: principal }
  {
    guardians: (list 10 principal),
    threshold: uint,
    recovery-delay: uint,
    emergency-contacts: (list 3 principal),
    last-updated: uint,
    is-active: bool
  }
)

(define-map executed-recoveries
  { user: principal, request-id: uint }
  {
    old-address: principal,
    new-address: principal,
    executed-at: uint,
    guardian-count: uint,
    recovery-type: (string-ascii 20)
  }
)

;; Data variables
(define-data-var request-counter uint u0)
(define-data-var total-recoveries uint u0)
(define-data-var recovery-fee uint u10000)
(define-data-var emergency-fee uint u50000)
(define-data-var protocol-treasury principal contract-owner)

;; Public functions

;; Recovery request management
(define-public (initiate-recovery (new-address principal) (recovery-hash (buff 32)) (is-emergency bool))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (request-id (+ (var-get request-counter) u1))
    (user-config (unwrap! (map-get? user-recovery-configs { user: caller }) ERR-NOT-FOUND))
    (execution-delay (if is-emergency 
                        (/ (get recovery-delay user-config) EMERGENCY-THRESHOLD-MULTIPLIER)
                        (get recovery-delay user-config)))
    (required-fee (if is-emergency (var-get emergency-fee) (var-get recovery-fee)))
  )
    (asserts! (get is-active user-config) ERR-UNAUTHORIZED)
    (asserts! (> (len recovery-hash) u0) ERR-INVALID-SIGNATURE)
    
    ;; Check if there's an active recovery request
    (asserts! (is-none (get-active-recovery caller)) ERR-ALREADY-EXISTS)
    
    ;; Transfer recovery fee
    (try! (stx-transfer? required-fee caller (var-get protocol-treasury)))
    
    ;; Create recovery request
    (map-set recovery-requests
      { request-id: request-id }
      {
        user: caller,
        new-address: new-address,
        guardians: (get guardians user-config),
        threshold: (if is-emergency 
                     (/ (get threshold user-config) EMERGENCY-THRESHOLD-MULTIPLIER)
                     (get threshold user-config)),
        approvals: (list),
        created-at: current-block,
        execution-block: (+ current-block execution-delay),
        status: "pending",
        recovery-hash: recovery-hash,
        challenge-deadline: (+ current-block CHALLENGE-PERIOD),
        is-emergency: is-emergency
      }
    )
    
    (var-set request-counter request-id)
    
    (ok request-id)
  )
)

;; Guardian approval process
(define-public (approve-recovery (request-id uint) (signature (buff 65)) (approval-hash (buff 32)))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (recovery-request (unwrap! (map-get? recovery-requests { request-id: request-id }) ERR-NOT-FOUND))
    (guardians-list (get guardians recovery-request))
  )
    (asserts! (is-eq (get status recovery-request) "pending") ERR-RECOVERY-NOT-ACTIVE)
    (asserts! (<= current-block (get execution-block recovery-request)) ERR-RECOVERY-EXPIRED)
    (asserts! (is-some (index-of guardians-list caller)) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? guardian-approvals { request-id: request-id, guardian: caller })) ERR-ALREADY-APPROVED)
    
    ;; Verify guardian signature
    (asserts! (verify-guardian-signature caller approval-hash signature) ERR-INVALID-SIGNATURE)
    
    ;; Record guardian approval
    (map-set guardian-approvals
      { request-id: request-id, guardian: caller }
      {
        signature: signature,
        timestamp: current-block,
        approval-hash: approval-hash,
        is-valid: true,
        verification-data: none
      }
    )
    
    ;; Update recovery request with new approval
    (let (
      (current-approvals (get approvals recovery-request))
      (updated-approvals (unwrap! (as-max-len? (append current-approvals caller) u10) ERR-GUARDIAN-NOT-ELIGIBLE))
      (approval-count (len updated-approvals))
      (required-threshold (get threshold recovery-request))
    )
      (map-set recovery-requests
        { request-id: request-id }
        (merge recovery-request {
          approvals: updated-approvals,
          status: (if (>= approval-count required-threshold) "approved" "pending")
        })
      )
      
      (ok approval-count)
    )
  )
)

;; Execute recovery after time lock and sufficient approvals
(define-public (execute-recovery (request-id uint))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (recovery-request (unwrap! (map-get? recovery-requests { request-id: request-id }) ERR-NOT-FOUND))
    (approval-count (len (get approvals recovery-request)))
    (required-threshold (get threshold recovery-request))
  )
    (asserts! (is-eq (get status recovery-request) "approved") ERR-INSUFFICIENT-APPROVALS)
    (asserts! (>= approval-count required-threshold) ERR-INSUFFICIENT-APPROVALS)
    (asserts! (>= current-block (get execution-block recovery-request)) ERR-TIME-LOCK-ACTIVE)
    (asserts! (<= current-block (+ (get execution-block recovery-request) MAX-RECOVERY-DURATION)) ERR-RECOVERY-EXPIRED)
    (asserts! (>= current-block (get challenge-deadline recovery-request)) ERR-CHALLENGE-PERIOD-ACTIVE)
    
    ;; Check if recovery has any unresolved challenges
    (asserts! (not (has-active-challenges request-id)) ERR-CHALLENGE-PERIOD-ACTIVE)
    
    ;; Execute recovery by updating status
    (map-set recovery-requests
      { request-id: request-id }
      (merge recovery-request {
        status: "executed"
      })
    )
    
    ;; Record executed recovery
    (map-set executed-recoveries
      { user: (get user recovery-request), request-id: request-id }
      {
        old-address: (get user recovery-request),
        new-address: (get new-address recovery-request),
        executed-at: current-block,
        guardian-count: approval-count,
        recovery-type: (if (get is-emergency recovery-request) "emergency" "standard")
      }
    )
    
    (var-set total-recoveries (+ (var-get total-recoveries) u1))
    
    (ok true)
  )
)

;; Challenge recovery request
(define-public (challenge-recovery (request-id uint) (challenge-reason (string-ascii 100)) (evidence-hash (buff 32)))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (recovery-request (unwrap! (map-get? recovery-requests { request-id: request-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq (get status recovery-request) "pending") ERR-RECOVERY-NOT-ACTIVE)
    (asserts! (<= current-block (get challenge-deadline recovery-request)) ERR-RECOVERY-EXPIRED)
    (asserts! (is-none (map-get? recovery-challenges { request-id: request-id, challenger: caller })) ERR-ALREADY-EXISTS)
    
    ;; Record challenge
    (map-set recovery-challenges
      { request-id: request-id, challenger: caller }
      {
        challenge-reason: challenge-reason,
        evidence-hash: evidence-hash,
        created-at: current-block,
        is-resolved: false,
        resolution: none
      }
    )
    
    ;; Update recovery request status
    (map-set recovery-requests
      { request-id: request-id }
      (merge recovery-request {
        status: "challenged"
      })
    )
    
    (ok true)
  )
)

;; Resolve recovery challenge
(define-public (resolve-challenge (request-id uint) (challenger principal) (resolution (string-ascii 50)))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (challenge-info (unwrap! (map-get? recovery-challenges { request-id: request-id, challenger: challenger }) ERR-NOT-FOUND))
    (recovery-request (unwrap! (map-get? recovery-requests { request-id: request-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq caller contract-owner) ERR-OWNER-ONLY)
    (asserts! (not (get is-resolved challenge-info)) ERR-ALREADY-EXECUTED)
    
    ;; Update challenge resolution
    (map-set recovery-challenges
      { request-id: request-id, challenger: challenger }
      (merge challenge-info {
        is-resolved: true,
        resolution: (some resolution)
      })
    )
    
    ;; Update recovery status based on resolution
    (let (
      (new-status (if (is-eq resolution "valid") "pending" "rejected"))
    )
      (map-set recovery-requests
        { request-id: request-id }
        (merge recovery-request {
          status: new-status
        })
      )
    )
    
    (ok true)
  )
)

;; User recovery configuration management
(define-public (configure-recovery (guardians-list (list 10 principal)) (threshold uint) (recovery-delay uint))
  (let (
    (caller tx-sender)
    (current-block burn-block-height)
    (guardian-count (len guardians-list))
  )
    (asserts! (and (>= threshold MIN-THRESHOLD) (<= threshold MAX-THRESHOLD)) ERR-INVALID-THRESHOLD)
    (asserts! (<= threshold guardian-count) ERR-INVALID-THRESHOLD)
    (asserts! (>= guardian-count threshold) ERR-INVALID-THRESHOLD)
    (asserts! (>= recovery-delay RECOVERY-DELAY) ERR-INVALID-THRESHOLD)
    
    ;; Set user recovery configuration
    (map-set user-recovery-configs
      { user: caller }
      {
        guardians: guardians-list,
        threshold: threshold,
        recovery-delay: recovery-delay,
        emergency-contacts: (list),
        last-updated: current-block,
        is-active: true
      }
    )
    
    (ok true)
  )
)

;; Emergency recovery initiation
(define-public (initiate-emergency-recovery (new-address principal) (recovery-hash (buff 32)) (emergency-contact principal))
  (let (
    (caller tx-sender)
    (user-config (unwrap! (map-get? user-recovery-configs { user: caller }) ERR-NOT-FOUND))
    (emergency-contacts (get emergency-contacts user-config))
  )
    (asserts! (is-some (index-of emergency-contacts emergency-contact)) ERR-UNAUTHORIZED)
    
    ;; Initiate emergency recovery with reduced threshold
    (initiate-recovery new-address recovery-hash true)
  )
)

;; Private functions

;; Verify guardian signature
(define-private (verify-guardian-signature (guardian principal) (message-hash (buff 32)) (signature (buff 65)))
  ;; Simplified signature verification - in production, use proper cryptographic verification
  (is-eq (len signature) u65)
)

;; Check for active recovery requests
(define-private (get-active-recovery (user principal))
  ;; Simplified implementation - should iterate through requests to find active ones
  none
)

;; Check if recovery request has active challenges
(define-private (has-active-challenges (request-id uint))
  ;; Simplified implementation - should check all challenges for the request
  false
)

;; Calculate required threshold based on guardian count
(define-private (calculate-threshold (guardian-count uint) (is-emergency bool))
  (let (
    (base-threshold (/ (+ guardian-count u1) u2))
  )
    (if is-emergency
        (/ base-threshold EMERGENCY-THRESHOLD-MULTIPLIER)
        base-threshold)
  )
)

;; Validate guardian list
(define-private (validate-guardian-list (guardians-list (list 10 principal)))
  (and
    (> (len guardians-list) u0)
    (<= (len guardians-list) u10)
  )
)

;; Read-only functions

(define-read-only (get-recovery-request (request-id uint))
  (map-get? recovery-requests { request-id: request-id })
)

(define-read-only (get-guardian-approval (request-id uint) (guardian principal))
  (map-get? guardian-approvals { request-id: request-id, guardian: guardian })
)

(define-read-only (get-user-config (user principal))
  (map-get? user-recovery-configs { user: user })
)

(define-read-only (get-recovery-challenge (request-id uint) (challenger principal))
  (map-get? recovery-challenges { request-id: request-id, challenger: challenger })
)

(define-read-only (get-executed-recovery (user principal) (request-id uint))
  (map-get? executed-recoveries { user: user, request-id: request-id })
)

(define-read-only (get-recovery-stats)
  {
    total-requests: (var-get request-counter),
    total-recoveries: (var-get total-recoveries),
    recovery-fee: (var-get recovery-fee),
    emergency-fee: (var-get emergency-fee)
  }
)

(define-read-only (is-recovery-executable (request-id uint))
  (match (map-get? recovery-requests { request-id: request-id })
    recovery-request
    (let (
      (approval-count (len (get approvals recovery-request)))
      (required-threshold (get threshold recovery-request))
      (current-block burn-block-height)
    )
      (and
        (is-eq (get status recovery-request) "approved")
        (>= approval-count required-threshold)
        (>= current-block (get execution-block recovery-request))
        (<= current-block (+ (get execution-block recovery-request) MAX-RECOVERY-DURATION))
        (not (has-active-challenges request-id))
      )
    )
    false
  )
)

;; Administrative functions
(define-public (set-recovery-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set recovery-fee new-fee)
    (ok true)
  )
)

(define-public (set-emergency-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set emergency-fee new-fee)
    (ok true)
  )
)

(define-public (set-protocol-treasury (new-treasury principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
    (var-set protocol-treasury new-treasury)
    (ok true)
  )
)