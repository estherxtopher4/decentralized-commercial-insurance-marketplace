;; Claims Processing Automator Smart Contract
;; Intelligent claims management system automating the entire claims lifecycle

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u2001))
(define-constant ERR_CLAIM_NOT_FOUND (err u2002))
(define-constant ERR_INVALID_PARAMETERS (err u2003))
(define-constant ERR_CLAIM_ALREADY_EXISTS (err u2004))
(define-constant ERR_INVALID_STATUS (err u2005))
(define-constant ERR_INSUFFICIENT_EVIDENCE (err u2006))
(define-constant ERR_PAYMENT_FAILED (err u2007))
(define-constant ERR_CLAIM_EXPIRED (err u2008))
(define-constant ERR_FRAUD_DETECTED (err u2009))
(define-constant ERR_VALIDATION_FAILED (err u2010))
(define-constant ERR_DISPUTE_ACTIVE (err u2011))
(define-constant ERR_SETTLEMENT_FAILED (err u2012))

;; Data Variables
(define-data-var total-claims uint u0)
(define-data-var total-settlements uint u0)
(define-data-var total-escrow-amount uint u0)
(define-data-var fraud-detection-threshold uint u750) ;; 75% confidence
(define-data-var auto-settlement-threshold uint u10000) ;; claims under 10k STX
(define-data-var platform-settlement-fee uint u250) ;; 2.5% fee

;; Data Maps
(define-map claims
  { claim-id: uint }
  {
    claimant: principal,
    policy-id: uint,
    claim-type: (string-ascii 50),
    incident-date: uint,
    reported-date: uint,
    claim-amount: uint,
    description: (string-ascii 500),
    status: (string-ascii 20), ;; pending, investigating, approved, denied, settled
    priority-level: uint, ;; 1-5 scale
    assigned-adjuster: (optional principal),
    auto-processable: bool,
    fraud-score: uint ;; 0-1000 scale
  }
)

(define-map claim-evidence
  { claim-id: uint, evidence-id: uint }
  {
    evidence-type: (string-ascii 50),
    evidence-hash: (string-ascii 64),
    submitted-by: principal,
    verified: bool,
    submission-date: uint,
    verification-date: (optional uint),
    verifier: (optional principal)
  }
)

(define-map claim-assessments
  { claim-id: uint }
  {
    assessor: principal,
    assessment-date: uint,
    liability-percentage: uint, ;; 0-100
    settlement-amount: uint,
    assessment-notes: (string-ascii 300),
    confidence-level: uint, ;; 0-100
    requires-review: bool
  }
)

(define-map settlements
  { claim-id: uint }
  {
    settlement-amount: uint,
    settlement-date: uint,
    payment-method: (string-ascii 30),
    escrow-released: bool,
    settlement-terms: (string-ascii 200),
    beneficiary: principal
  }
)

(define-map escrow-funds
  { claim-id: uint }
  {
    depositor: principal,
    amount: uint,
    deposit-date: uint,
    release-conditions: (string-ascii 200),
    is-locked: bool
  }
)

(define-map claim-disputes
  { claim-id: uint }
  {
    disputer: principal,
    dispute-reason: (string-ascii 200),
    dispute-date: uint,
    arbitrator: (optional principal),
    resolution: (optional (string-ascii 200)),
    status: (string-ascii 20) ;; active, resolved, rejected
  }
)

(define-map adjusters
  { adjuster: principal }
  {
    is-active: bool,
    specialization: (string-ascii 50),
    certification-level: uint,
    assigned-claims: uint,
    success-rate: uint, ;; percentage
    registration-date: uint
  }
)

(define-map fraud-indicators
  { claim-id: uint }
  {
    duplicate-check: bool,
    timing-analysis: uint, ;; risk score 0-100
    amount-analysis: uint, ;; risk score 0-100
    pattern-match: uint, ;; risk score 0-100
    verification-issues: uint,
    final-score: uint
  }
)

(define-map claim-workflow
  { claim-id: uint, step: uint }
  {
    step-name: (string-ascii 50),
    completed: bool,
    completion-date: (optional uint),
    assigned-to: (optional principal),
    notes: (string-ascii 200)
  }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-claim-owner (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim (is-eq tx-sender (get claimant claim))
    false
  )
)

(define-private (is-authorized-adjuster (adjuster principal))
  (match (map-get? adjusters { adjuster: adjuster })
    adjuster-info (get is-active adjuster-info)
    false
  )
)

;; Claim Submission Functions
(define-public (submit-claim (policy-id uint) (claim-type (string-ascii 50)) 
                           (incident-date uint) (claim-amount uint) 
                           (description (string-ascii 500)))
  (let (
    (claim-id (+ (var-get total-claims) u1))
    (priority (calculate-priority claim-amount claim-type))
    (auto-processable (is-auto-processable claim-amount claim-type))
  )
    (if (and (> claim-amount u0) (> (len description) u10) 
             (> incident-date u0) (<= incident-date stacks-block-height))
      (begin
        (map-set claims
          { claim-id: claim-id }
          {
            claimant: tx-sender,
            policy-id: policy-id,
            claim-type: claim-type,
            incident-date: incident-date,
            reported-date: stacks-block-height,
            claim-amount: claim-amount,
            description: description,
            status: "pending",
            priority-level: priority,
            assigned-adjuster: none,
            auto-processable: auto-processable,
            fraud-score: u0
          }
        )
        ;; Initialize workflow
        (initialize-claim-workflow claim-id)
        (var-set total-claims claim-id)
        (ok claim-id)
      )
      ERR_INVALID_PARAMETERS
    )
  )
)

(define-private (calculate-priority (amount uint) (claim-type (string-ascii 50)))
  (let (
    (amount-priority (if (> amount u100000) u5
                     (if (> amount u50000) u4
                     (if (> amount u10000) u3
                     (if (> amount u5000) u2 u1)))))
    (type-priority (if (is-eq claim-type "medical-emergency") u5
                   (if (is-eq claim-type "property-damage") u4
                   (if (is-eq claim-type "business-interruption") u3 u2))))
  )
    (if (> amount-priority type-priority) amount-priority type-priority)
  )
)

(define-private (is-auto-processable (amount uint) (claim-type (string-ascii 50)))
  (and (< amount (var-get auto-settlement-threshold))
       (not (is-eq claim-type "fraud-suspected"))
       (not (is-eq claim-type "complex-liability")))
)

(define-private (initialize-claim-workflow (claim-id uint))
  (begin
    (map-set claim-workflow
      { claim-id: claim-id, step: u1 }
      {
        step-name: "initial-review",
        completed: false,
        completion-date: none,
        assigned-to: none,
        notes: "Claim submitted, awaiting initial review"
      }
    )
    (map-set claim-workflow
      { claim-id: claim-id, step: u2 }
      {
        step-name: "fraud-check",
        completed: false,
        completion-date: none,
        assigned-to: none,
        notes: "Pending automated fraud detection"
      }
    )
    (map-set claim-workflow
      { claim-id: claim-id, step: u3 }
      {
        step-name: "evidence-collection",
        completed: false,
        completion-date: none,
        assigned-to: none,
        notes: "Collecting supporting evidence"
      }
    )
  )
)

;; Evidence Management Functions
(define-public (submit-evidence (claim-id uint) (evidence-type (string-ascii 50)) 
                               (evidence-hash (string-ascii 64)))
  (if (is-claim-owner claim-id)
    (match (map-get? claims { claim-id: claim-id })
      claim
        (let ((evidence-id (get-next-evidence-id claim-id)))
          (if (and (> (len evidence-type) u0) (> (len evidence-hash) u0))
            (begin
              (map-set claim-evidence
                { claim-id: claim-id, evidence-id: evidence-id }
                {
                  evidence-type: evidence-type,
                  evidence-hash: evidence-hash,
                  submitted-by: tx-sender,
                  verified: false,
                  submission-date: stacks-block-height,
                  verification-date: none,
                  verifier: none
                }
              )
              (update-workflow-step claim-id u3 true)
              (ok evidence-id)
            )
            ERR_INVALID_PARAMETERS
          )
        )
      ERR_CLAIM_NOT_FOUND
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-private (get-next-evidence-id (claim-id uint))
  ;; Simplified - in production would track evidence count per claim
  u1
)

(define-public (verify-evidence (claim-id uint) (evidence-id uint))
  (if (is-authorized-adjuster tx-sender)
    (match (map-get? claim-evidence { claim-id: claim-id, evidence-id: evidence-id })
      evidence
        (begin
          (map-set claim-evidence
            { claim-id: claim-id, evidence-id: evidence-id }
            (merge evidence {
              verified: true,
              verification-date: (some stacks-block-height),
              verifier: (some tx-sender)
            })
          )
          (ok true)
        )
      ERR_CLAIM_NOT_FOUND
    )
    ERR_NOT_AUTHORIZED
  )
)

;; Fraud Detection Functions
(define-public (run-fraud-detection (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim
      (let (
        (duplicate-score (check-duplicate-claims (get claimant claim) (get incident-date claim)))
        (timing-score (analyze-timing-patterns (get incident-date claim) (get reported-date claim)))
        (amount-score (analyze-amount-patterns (get claim-amount claim) (get claim-type claim)))
        (pattern-score (check-fraud-patterns claim-id))
        (final-score (/ (+ duplicate-score timing-score amount-score pattern-score) u4))
      )
        (begin
          (map-set fraud-indicators
            { claim-id: claim-id }
            {
              duplicate-check: (> duplicate-score u500),
              timing-analysis: timing-score,
              amount-analysis: amount-score,
              pattern-match: pattern-score,
              verification-issues: u0,
              final-score: final-score
            }
          )
          ;; Update claim fraud score
          (map-set claims
            { claim-id: claim-id }
            (merge claim { fraud-score: final-score })
          )
          (update-workflow-step claim-id u2 true)
          (ok final-score)
        )
      )
    ERR_CLAIM_NOT_FOUND
  )
)

(define-private (check-duplicate-claims (claimant principal) (incident-date uint))
  ;; Simplified duplicate check - would be more sophisticated in production
  (if (< (- stacks-block-height incident-date) u720) u300 u100) ;; Higher score if recent
)

(define-private (analyze-timing-patterns (incident-date uint) (reported-date uint))
  (let ((reporting-delay (- reported-date incident-date)))
    (if (> reporting-delay u8760) u800  ;; Delayed reporting > 1 year
     (if (> reporting-delay u4380) u400  ;; Delayed reporting > 6 months
      u100))  ;; Normal reporting
  )
)

(define-private (analyze-amount-patterns (amount uint) (claim-type (string-ascii 50)))
  (let (
    (type-average (get-average-claim-amount claim-type))
    (deviation (if (> amount type-average) 
                  (/ (* (- amount type-average) u100) type-average)
                  u0))
  )
    (if (> deviation u200) u600  ;; 200% above average
     (if (> deviation u100) u300  ;; 100% above average
      u50))  ;; Normal range
  )
)

(define-private (get-average-claim-amount (claim-type (string-ascii 50)))
  ;; Simplified - would calculate from historical data
  u25000
)

(define-private (check-fraud-patterns (claim-id uint))
  ;; Simplified pattern matching
  u200
)

;; Claims Assessment Functions
(define-public (assess-claim (claim-id uint) (liability-percentage uint) 
                           (settlement-amount uint) (notes (string-ascii 300)))
  (if (is-authorized-adjuster tx-sender)
    (match (map-get? claims { claim-id: claim-id })
      claim
        (if (and (<= liability-percentage u100) (> settlement-amount u0)
                 (<= settlement-amount (get claim-amount claim)))
          (let (
            (confidence (calculate-assessment-confidence claim-id))
            (requires-review (or (> (get fraud-score claim) (var-get fraud-detection-threshold))
                                (< confidence u700)
                                (> settlement-amount u50000)))
          )
            (begin
              (map-set claim-assessments
                { claim-id: claim-id }
                {
                  assessor: tx-sender,
                  assessment-date: stacks-block-height,
                  liability-percentage: liability-percentage,
                  settlement-amount: settlement-amount,
                  assessment-notes: notes,
                  confidence-level: confidence,
                  requires-review: requires-review
                }
              )
              (if (not requires-review)
                (try! (auto-approve-claim claim-id))
                (try! (flag-for-review claim-id)))
              (ok true)
            )
          )
          ERR_INVALID_PARAMETERS
        )
      ERR_CLAIM_NOT_FOUND
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-private (calculate-assessment-confidence (claim-id uint))
  (let (
    (evidence-score (count-verified-evidence claim-id))
    (fraud-penalty (/ (get-fraud-score claim-id) u10))
    (base-confidence u800)
  )
    (if (> fraud-penalty (+ base-confidence evidence-score)) u0
        (- (+ base-confidence evidence-score) fraud-penalty))
  )
)

(define-private (count-verified-evidence (claim-id uint))
  ;; Simplified - would count actual verified evidence
  u150
)

(define-private (get-fraud-score (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim (get fraud-score claim)
    u0
  )
)

(define-private (auto-approve-claim (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim
      (begin
        (map-set claims
          { claim-id: claim-id }
          (merge claim { status: "approved" })
        )
        (ok true)
      )
    ERR_CLAIM_NOT_FOUND
  )
)

(define-private (flag-for-review (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim
      (begin
        (map-set claims
          { claim-id: claim-id }
          (merge claim { status: "investigating" })
        )
        (ok true)
      )
    ERR_CLAIM_NOT_FOUND
  )
)

;; Settlement Functions
(define-public (deposit-escrow (claim-id uint) (amount uint))
  (if (> amount u0)
    (match (map-get? claims { claim-id: claim-id })
      claim
        (begin
          (map-set escrow-funds
            { claim-id: claim-id }
            {
              depositor: tx-sender,
              amount: amount,
              deposit-date: stacks-block-height,
              release-conditions: "Approved settlement",
              is-locked: true
            }
          )
          (var-set total-escrow-amount (+ (var-get total-escrow-amount) amount))
          (ok true)
        )
      ERR_CLAIM_NOT_FOUND
    )
    ERR_INVALID_PARAMETERS
  )
)

(define-public (settle-claim (claim-id uint))
  (match (map-get? claims { claim-id: claim-id })
    claim
      (match (map-get? claim-assessments { claim-id: claim-id })
        assessment
          (if (is-eq (get status claim) "approved")
            (match (map-get? escrow-funds { claim-id: claim-id })
              escrow
                (if (and (get is-locked escrow)
                        (>= (get amount escrow) (get settlement-amount assessment)))
                  (let (
                    (settlement-amount (get settlement-amount assessment))
                    (fee (/ (* settlement-amount (var-get platform-settlement-fee)) u10000))
                    (net-settlement (- settlement-amount fee))
                  )
                    (begin
                      (map-set settlements
                        { claim-id: claim-id }
                        {
                          settlement-amount: net-settlement,
                          settlement-date: stacks-block-height,
                          payment-method: "escrow-release",
                          escrow-released: true,
                          settlement-terms: "Full settlement as assessed",
                          beneficiary: (get claimant claim)
                        }
                      )
                      (map-set escrow-funds
                        { claim-id: claim-id }
                        (merge escrow { is-locked: false })
                      )
                      (map-set claims
                        { claim-id: claim-id }
                        (merge claim { status: "settled" })
                      )
                      (var-set total-settlements (+ (var-get total-settlements) u1))
                      (var-set total-escrow-amount (- (var-get total-escrow-amount) 
                                                     (get amount escrow)))
                      (ok net-settlement)
                    )
                  )
                  ERR_SETTLEMENT_FAILED
                )
              ERR_CLAIM_NOT_FOUND
            )
            ERR_INVALID_STATUS
          )
        ERR_CLAIM_NOT_FOUND
      )
    ERR_CLAIM_NOT_FOUND
  )
)

;; Dispute Management
(define-public (file-dispute (claim-id uint) (reason (string-ascii 200)))
  (if (is-claim-owner claim-id)
    (match (map-get? claims { claim-id: claim-id })
      claim
        (if (> (len reason) u10)
          (begin
            (map-set claim-disputes
              { claim-id: claim-id }
              {
                disputer: tx-sender,
                dispute-reason: reason,
                dispute-date: stacks-block-height,
                arbitrator: none,
                resolution: none,
                status: "active"
              }
            )
            (map-set claims
              { claim-id: claim-id }
              (merge claim { status: "disputed" })
            )
            (ok true)
          )
          ERR_INVALID_PARAMETERS
        )
      ERR_CLAIM_NOT_FOUND
    )
    ERR_NOT_AUTHORIZED
  )
)

;; Adjuster Management
(define-public (register-adjuster (specialization (string-ascii 50)) (certification-level uint))
  (if (> (len specialization) u0)
    (begin
      (map-set adjusters
        { adjuster: tx-sender }
        {
          is-active: true,
          specialization: specialization,
          certification-level: certification-level,
          assigned-claims: u0,
          success-rate: u100, ;; Start at 100%
          registration-date: stacks-block-height
        }
      )
      (ok true)
    )
    ERR_INVALID_PARAMETERS
  )
)

;; Utility Functions
(define-private (update-workflow-step (claim-id uint) (step uint) (completed bool))
  (match (map-get? claim-workflow { claim-id: claim-id, step: step })
    workflow
      (map-set claim-workflow
        { claim-id: claim-id, step: step }
        (merge workflow {
          completed: completed,
          completion-date: (if completed (some stacks-block-height) none)
        })
      )
    false
  )
)

;; Admin Functions
(define-public (update-fraud-threshold (new-threshold uint))
  (if (is-contract-owner)
    (if (and (> new-threshold u0) (< new-threshold u1000))
      (begin
        (var-set fraud-detection-threshold new-threshold)
        (ok true)
      )
      ERR_INVALID_PARAMETERS
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-public (update-auto-settlement-threshold (new-threshold uint))
  (if (is-contract-owner)
    (if (> new-threshold u0)
      (begin
        (var-set auto-settlement-threshold new-threshold)
        (ok true)
      )
      ERR_INVALID_PARAMETERS
    )
    ERR_NOT_AUTHORIZED
  )
)

;; Read-only Functions
(define-read-only (get-claim-info (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-claim-assessment (claim-id uint))
  (map-get? claim-assessments { claim-id: claim-id })
)

(define-read-only (get-settlement-info (claim-id uint))
  (map-get? settlements { claim-id: claim-id })
)

(define-read-only (get-fraud-indicators (claim-id uint))
  (map-get? fraud-indicators { claim-id: claim-id })
)

(define-read-only (get-escrow-info (claim-id uint))
  (map-get? escrow-funds { claim-id: claim-id })
)

(define-read-only (get-dispute-info (claim-id uint))
  (map-get? claim-disputes { claim-id: claim-id })
)

(define-read-only (get-adjuster-info (adjuster principal))
  (map-get? adjusters { adjuster: adjuster })
)

(define-read-only (get-platform-stats)
  {
    total-claims: (var-get total-claims),
    total-settlements: (var-get total-settlements),
    total-escrow-amount: (var-get total-escrow-amount),
    fraud-detection-threshold: (var-get fraud-detection-threshold),
    auto-settlement-threshold: (var-get auto-settlement-threshold),
    platform-settlement-fee: (var-get platform-settlement-fee)
  }
)

