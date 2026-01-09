;; NGO Disaster Resilience Bonds Smart Contract
;; Manages bond issuance for disaster preparedness with verification-based fund release

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-bond-inactive (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-insufficient-funds (err u106))
(define-constant err-milestone-incomplete (err u107))
(define-constant err-invalid-validator (err u108))
(define-constant err-already-verified (err u109))
(define-constant err-bond-expired (err u110))
(define-constant err-minimum-not-met (err u111))
(define-constant err-invalid-parameters (err u112))

;; Disaster types
(define-constant disaster-flood u1)
(define-constant disaster-earthquake u2)
(define-constant disaster-hurricane u3)
(define-constant disaster-wildfire u4)
(define-constant disaster-tornado u5)
(define-constant disaster-tsunami u6)

;; Bond status
(define-constant status-active u1)
(define-constant status-funded u2)
(define-constant status-completed u3)
(define-constant status-expired u4)

;; Data Variables
(define-data-var bond-counter uint u0)
(define-data-var community-counter uint u0)
(define-data-var validator-counter uint u0)
(define-data-var minimum-validator-approvals uint u3)
(define-data-var contract-initialized bool false)

;; Data Maps

;; Bond registry
(define-map bonds
  { bond-id: uint }
  {
    ngo: principal,
    disaster-type: uint,
    target-amount: uint,
    raised-amount: uint,
    total-milestones: uint,
    completed-milestones: uint,
    status: uint,
    creation-block: uint,
    expiration-block: uint,
    community-id: uint,
    return-rate: uint
  }
)

;; Investment tracking
(define-map investments
  { bond-id: uint, investor: principal }
  { amount: uint, claimed: bool }
)

;; Validator registry
(define-map validators
  { validator: principal }
  {
    active: bool,
    validations-completed: uint,
    reputation-score: uint,
    registered-block: uint
  }
)

;; Community preparation profiles
(define-map communities
  { community-id: uint }
  {
    name: (string-ascii 100),
    coordinator: principal,
    disaster-type: uint,
    infrastructure-ready: bool,
    supplies-ready: bool,
    training-completed: bool,
    communication-ready: bool,
    registered-block: uint,
    certified: bool
  }
)

;; Milestone verification tracking
(define-map milestone-verifications
  { bond-id: uint, milestone-number: uint }
  {
    verified: bool,
    verification-block: uint,
    validator-approvals: uint,
    funds-released: uint
  }
)

;; Validator approvals for milestones
(define-map validator-milestone-approvals
  { bond-id: uint, milestone-number: uint, validator: principal }
  { approved: bool, approval-block: uint }
)

;; Bond investor list
(define-map bond-investors
  { bond-id: uint, investor-index: uint }
  { investor: principal }
)

(define-map bond-investor-count
  { bond-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-bond (bond-id uint))
  (map-get? bonds { bond-id: bond-id })
)

(define-read-only (get-investment (bond-id uint) (investor principal))
  (map-get? investments { bond-id: bond-id, investor: investor })
)

(define-read-only (get-validator (validator principal))
  (map-get? validators { validator: validator })
)

(define-read-only (get-community (community-id uint))
  (map-get? communities { community-id: community-id })
)

(define-read-only (get-milestone-verification (bond-id uint) (milestone-number uint))
  (map-get? milestone-verifications { bond-id: bond-id, milestone-number: milestone-number })
)

(define-read-only (get-validator-approval (bond-id uint) (milestone-number uint) (validator principal))
  (map-get? validator-milestone-approvals { bond-id: bond-id, milestone-number: milestone-number, validator: validator })
)

(define-read-only (get-bond-counter)
  (var-get bond-counter)
)

(define-read-only (get-community-counter)
  (var-get community-counter)
)

(define-read-only (is-validator (validator principal))
  (match (map-get? validators { validator: validator })
    validator-data (get active validator-data)
    false
  )
)

;; Private functions

(define-private (is-valid-disaster-type (disaster-type uint))
  (and 
    (>= disaster-type disaster-flood)
    (<= disaster-type disaster-tsunami)
  )
)

(define-private (calculate-milestone-payout (bond-id uint) (total-amount uint) (total-milestones uint))
  (/ total-amount total-milestones)
)

;; Public functions

(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get contract-initialized)) err-already-exists)
    (var-set contract-initialized true)
    (ok true)
  )
)

(define-public (register-validator (validator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? validators { validator: validator })) err-already-exists)
    (map-set validators
      { validator: validator }
      {
        active: true,
        validations-completed: u0,
        reputation-score: u100,
        registered-block: stacks-block-height
      }
    )
    (var-set validator-counter (+ (var-get validator-counter) u1))
    (ok true)
  )
)

(define-public (update-validator-status (validator principal) (active bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (let ((validator-data (unwrap! (map-get? validators { validator: validator }) err-not-found)))
      (map-set validators
        { validator: validator }
        (merge validator-data { active: active })
      )
      (ok true)
    )
  )
)

(define-public (register-community (name (string-ascii 100)) (coordinator principal) (disaster-type uint))
  (begin
    (asserts! (is-valid-disaster-type disaster-type) err-invalid-parameters)
    (let ((new-community-id (+ (var-get community-counter) u1)))
      (map-set communities
        { community-id: new-community-id }
        {
          name: name,
          coordinator: coordinator,
          disaster-type: disaster-type,
          infrastructure-ready: false,
          supplies-ready: false,
          training-completed: false,
          communication-ready: false,
          registered-block: stacks-block-height,
          certified: false
        }
      )
      (var-set community-counter new-community-id)
      (ok new-community-id)
    )
  )
)

(define-public (create-bond (disaster-type uint) (target-amount uint) (total-milestones uint) (duration-blocks uint) (community-id uint) (return-rate uint))
  (begin
    (asserts! (is-valid-disaster-type disaster-type) err-invalid-parameters)
    (asserts! (> target-amount u0) err-invalid-amount)
    (asserts! (> total-milestones u0) err-invalid-parameters)
    (asserts! (is-some (map-get? communities { community-id: community-id })) err-not-found)
    (let ((new-bond-id (+ (var-get bond-counter) u1)))
      (map-set bonds
        { bond-id: new-bond-id }
        {
          ngo: tx-sender,
          disaster-type: disaster-type,
          target-amount: target-amount,
          raised-amount: u0,
          total-milestones: total-milestones,
          completed-milestones: u0,
          status: status-active,
          creation-block: stacks-block-height,
          expiration-block: (+ stacks-block-height duration-blocks),
          community-id: community-id,
          return-rate: return-rate
        }
      )
      (map-set bond-investor-count { bond-id: new-bond-id } { count: u0 })
      (var-set bond-counter new-bond-id)
      (ok new-bond-id)
    )
  )
)

(define-public (invest-in-bond (bond-id uint) (amount uint))
  (let (
    (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
    (current-investment (default-to { amount: u0, claimed: false } (map-get? investments { bond-id: bond-id, investor: tx-sender })))
    (investor-count-data (unwrap! (map-get? bond-investor-count { bond-id: bond-id }) err-not-found))
  )
    (asserts! (is-eq (get status bond) status-active) err-bond-inactive)
    (asserts! (< stacks-block-height (get expiration-block bond)) err-bond-expired)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= (+ (get raised-amount bond) amount) (get target-amount bond)) err-invalid-amount)
    
    ;; Transfer STX from investor to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update investment record
    (map-set investments
      { bond-id: bond-id, investor: tx-sender }
      { amount: (+ (get amount current-investment) amount), claimed: false }
    )
    
    ;; Add to investor list if new investor
    (if (is-eq (get amount current-investment) u0)
      (begin
        (map-set bond-investors
          { bond-id: bond-id, investor-index: (get count investor-count-data) }
          { investor: tx-sender }
        )
        (map-set bond-investor-count
          { bond-id: bond-id }
          { count: (+ (get count investor-count-data) u1) }
        )
      )
      true
    )
    
    ;; Update bond raised amount
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { raised-amount: (+ (get raised-amount bond) amount) })
    )
    
    ;; Check if target reached and update status
    (if (is-eq (+ (get raised-amount bond) amount) (get target-amount bond))
      (map-set bonds
        { bond-id: bond-id }
        (merge bond { raised-amount: (get target-amount bond), status: status-funded })
      )
      true
    )
    
    (ok true)
  )
)

(define-public (submit-verification (bond-id uint) (milestone-number uint))
  (let (
    (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
    (milestone (default-to 
      { verified: false, verification-block: u0, validator-approvals: u0, funds-released: u0 }
      (map-get? milestone-verifications { bond-id: bond-id, milestone-number: milestone-number })
    ))
    (validator-data (unwrap! (map-get? validators { validator: tx-sender }) err-invalid-validator))
    (existing-approval (map-get? validator-milestone-approvals { bond-id: bond-id, milestone-number: milestone-number, validator: tx-sender }))
  )
    (asserts! (get active validator-data) err-unauthorized)
    (asserts! (is-eq (get status bond) status-funded) err-bond-inactive)
    (asserts! (<= milestone-number (get total-milestones bond)) err-invalid-parameters)
    (asserts! (is-none existing-approval) err-already-verified)
    (asserts! (not (get verified milestone)) err-already-verified)
    
    ;; Record validator approval
    (map-set validator-milestone-approvals
      { bond-id: bond-id, milestone-number: milestone-number, validator: tx-sender }
      { approved: true, approval-block: stacks-block-height }
    )
    
    ;; Update milestone verification
    (let ((new-approvals (+ (get validator-approvals milestone) u1)))
      (map-set milestone-verifications
        { bond-id: bond-id, milestone-number: milestone-number }
        (merge milestone { validator-approvals: new-approvals })
      )
      
      ;; Update validator stats
      (map-set validators
        { validator: tx-sender }
        (merge validator-data { validations-completed: (+ (get validations-completed validator-data) u1) })
      )
      
      (ok new-approvals)
    )
  )
)

(define-public (approve-milestone (bond-id uint) (milestone-number uint))
  (let (
    (bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found))
    (milestone (unwrap! (map-get? milestone-verifications { bond-id: bond-id, milestone-number: milestone-number }) err-not-found))
    (payout-amount (calculate-milestone-payout bond-id (get target-amount bond) (get total-milestones bond)))
  )
    (asserts! (is-eq tx-sender (get ngo bond)) err-unauthorized)
    (asserts! (>= (get validator-approvals milestone) (var-get minimum-validator-approvals)) err-milestone-incomplete)
    (asserts! (not (get verified milestone)) err-already-verified)
    
    ;; Mark milestone as verified
    (map-set milestone-verifications
      { bond-id: bond-id, milestone-number: milestone-number }
      (merge milestone { verified: true, verification-block: stacks-block-height, funds-released: payout-amount })
    )
    
    ;; Release funds to NGO
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get ngo bond))))
    
    ;; Update bond milestone completion
    (map-set bonds
      { bond-id: bond-id }
      (merge bond { completed-milestones: (+ (get completed-milestones bond) u1) })
    )
    
    ;; Check if all milestones completed
    (if (is-eq (+ (get completed-milestones bond) u1) (get total-milestones bond))
      (map-set bonds
        { bond-id: bond-id }
        (merge bond { completed-milestones: (get total-milestones bond), status: status-completed })
      )
      true
    )
    
    (ok true)
  )
)

(define-public (update-preparation-status (community-id uint) (infrastructure bool) (supplies bool) (training bool) (communication bool))
  (let ((community (unwrap! (map-get? communities { community-id: community-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get coordinator community)) err-unauthorized)
    
    (map-set communities
      { community-id: community-id }
      (merge community {
        infrastructure-ready: infrastructure,
        supplies-ready: supplies,
        training-completed: training,
        communication-ready: communication
      })
    )
    (ok true)
  )
)

(define-public (claim-completion-certificate (community-id uint))
  (let ((community (unwrap! (map-get? communities { community-id: community-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get coordinator community)) err-unauthorized)
    (asserts! (get infrastructure-ready community) err-milestone-incomplete)
    (asserts! (get supplies-ready community) err-milestone-incomplete)
    (asserts! (get training-completed community) err-milestone-incomplete)
    (asserts! (get communication-ready community) err-milestone-incomplete)
    
    (map-set communities
      { community-id: community-id }
      (merge community { certified: true })
    )
    (ok true)
  )
)

(define-public (close-bond (bond-id uint))
  (let ((bond (unwrap! (map-get? bonds { bond-id: bond-id }) err-not-found)))
    (asserts! (is-eq tx-sender (get ngo bond)) err-unauthorized)
    (asserts! (or 
      (is-eq (get status bond) status-completed)
      (>= stacks-block-height (get expiration-block bond))
    ) err-bond-inactive)
    
    (if (>= stacks-block-height (get expiration-block bond))
      (map-set bonds { bond-id: bond-id } (merge bond { status: status-expired }))
      true
    )
    (ok true)
  )
)

;; title: disaster-resilience-bonds
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

