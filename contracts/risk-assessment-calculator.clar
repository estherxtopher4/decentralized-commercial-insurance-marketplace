;; Risk Assessment Calculator Smart Contract
;; Advanced algorithmic system for evaluating business risk profiles and calculating premiums

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u1001))
(define-constant ERR_BUSINESS_NOT_FOUND (err u1002))
(define-constant ERR_INVALID_PARAMETERS (err u1003))
(define-constant ERR_RISK_ASSESSMENT_FAILED (err u1004))
(define-constant ERR_PREMIUM_CALCULATION_FAILED (err u1005))
(define-constant ERR_INSUFFICIENT_DATA (err u1006))
(define-constant ERR_ASSESSMENT_EXISTS (err u1007))
(define-constant ERR_INVALID_INDUSTRY (err u1008))
(define-constant ERR_INVALID_RISK_SCORE (err u1009))
(define-constant ERR_COMPLIANCE_CHECK_FAILED (err u1010))

;; Data Variables
(define-data-var total-businesses uint u0)
(define-data-var total-assessments uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var base-premium-rate uint u5000) ;; 50% base rate

;; Data Maps
(define-map businesses
  { business-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    industry: (string-ascii 50),
    location: (string-ascii 100),
    employee-count: uint,
    annual-revenue: uint,
    years-in-operation: uint,
    registration-block: uint,
    is-active: bool
  }
)

(define-map risk-assessments
  { business-id: uint }
  {
    risk-score: uint, ;; 1-1000 scale
    risk-category: (string-ascii 20),
    assessment-date: uint,
    assessor: principal,
    confidence-level: uint, ;; 1-100 scale
    premium-rate: uint, ;; basis points
    factors: {
      industry-risk: uint,
      financial-risk: uint,
      operational-risk: uint,
      location-risk: uint,
      compliance-risk: uint
    },
    valid-until: uint
  }
)

(define-map industry-risk-multipliers
  { industry: (string-ascii 50) }
  { multiplier: uint } ;; basis points, 10000 = 1.0
)

(define-map location-risk-factors
  { location: (string-ascii 100) }
  { risk-factor: uint } ;; 1-100 scale
)

(define-map premium-calculations
  { business-id: uint, coverage-type: (string-ascii 50) }
  {
    base-premium: uint,
    risk-adjusted-premium: uint,
    coverage-amount: uint,
    calculated-date: uint,
    valid-until: uint,
    calculation-factors: {
      risk-multiplier: uint,
      industry-adjustment: uint,
      location-adjustment: uint,
      size-adjustment: uint
    }
  }
)

(define-map risk-history
  { business-id: uint, assessment-number: uint }
  {
    previous-score: uint,
    new-score: uint,
    change-reason: (string-ascii 100),
    updated-date: uint
  }
)

(define-map compliance-records
  { business-id: uint }
  {
    regulatory-score: uint,
    last-compliance-check: uint,
    violations: uint,
    certifications: uint,
    compliance-status: (string-ascii 20)
  }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-business-owner (business-id uint))
  (match (map-get? businesses { business-id: business-id })
    business (is-eq tx-sender (get owner business))
    false
  )
)

;; Business Registration Functions
(define-public (register-business (name (string-ascii 100)) (industry (string-ascii 50)) 
                                 (location (string-ascii 100)) (employee-count uint) 
                                 (annual-revenue uint) (years-in-operation uint))
  (let ((business-id (+ (var-get total-businesses) u1)))
    (if (and (> (len name) u0) (> (len industry) u0) (> (len location) u0)
             (> employee-count u0) (> annual-revenue u0))
      (begin
        (map-set businesses
          { business-id: business-id }
          {
            owner: tx-sender,
            name: name,
            industry: industry,
            location: location,
            employee-count: employee-count,
            annual-revenue: annual-revenue,
            years-in-operation: years-in-operation,
            registration-block: stacks-block-height,
            is-active: true
          }
        )
        (var-set total-businesses business-id)
        (ok business-id)
      )
      ERR_INVALID_PARAMETERS
    )
  )
)

(define-public (update-business-info (business-id uint) (employee-count uint) 
                                    (annual-revenue uint))
  (if (is-business-owner business-id)
    (match (map-get? businesses { business-id: business-id })
      business
        (begin
          (map-set businesses
            { business-id: business-id }
            (merge business {
              employee-count: employee-count,
              annual-revenue: annual-revenue
            })
          )
          (ok true)
        )
      ERR_BUSINESS_NOT_FOUND
    )
    ERR_NOT_AUTHORIZED
  )
)

;; Risk Assessment Functions
(define-private (calculate-industry-risk (industry (string-ascii 50)))
  (match (map-get? industry-risk-multipliers { industry: industry })
    multiplier (get multiplier multiplier)
    u7500 ;; default moderate risk
  )
)

(define-private (calculate-financial-risk (annual-revenue uint) (years-in-operation uint))
  (let (
    (revenue-score (if (> annual-revenue u10000000) u2000 
                    (if (> annual-revenue u1000000) u4000
                    (if (> annual-revenue u100000) u6000 u8000))))
    (experience-score (if (> years-in-operation u10) u2000
                      (if (> years-in-operation u5) u4000
                      (if (> years-in-operation u2) u6000 u8000))))
  )
    (/ (+ revenue-score experience-score) u2)
  )
)

(define-private (calculate-operational-risk (employee-count uint))
  (if (> employee-count u500) u3000
   (if (> employee-count u100) u4000
    (if (> employee-count u20) u5000
     (if (> employee-count u5) u6000 u7000))))
)

(define-private (calculate-location-risk (location (string-ascii 100)))
  (match (map-get? location-risk-factors { location: location })
    risk-data (* (get risk-factor risk-data) u100) ;; convert to basis points
    u5000 ;; default moderate risk
  )
)

(define-private (calculate-compliance-risk (business-id uint))
  (match (map-get? compliance-records { business-id: business-id })
    compliance
      (let (
        (violations (get violations compliance))
        (certifications (get certifications compliance))
      )
        (if (> violations u5) u9000
         (if (> violations u2) u7000
          (if (> violations u0) u5000
           (if (> certifications u3) u2000 u3000))))
      )
    u5000 ;; default if no compliance record
  )
)

(define-public (conduct-risk-assessment (business-id uint))
  (match (map-get? businesses { business-id: business-id })
    business
      (if (get is-active business)
        (let (
          (industry-risk (calculate-industry-risk (get industry business)))
          (financial-risk (calculate-financial-risk (get annual-revenue business) 
                                                   (get years-in-operation business)))
          (operational-risk (calculate-operational-risk (get employee-count business)))
          (location-risk (calculate-location-risk (get location business)))
          (compliance-risk (calculate-compliance-risk business-id))
          (total-risk (/ (+ industry-risk financial-risk operational-risk 
                           location-risk compliance-risk) u5))
          (risk-score (if (> total-risk u1000) u1000 total-risk))
          (risk-category (get-risk-category risk-score))
          (confidence-level (calculate-confidence-level business-id))
        )
          (begin
            (map-set risk-assessments
              { business-id: business-id }
              {
                risk-score: risk-score,
                risk-category: risk-category,
                assessment-date: stacks-block-height,
                assessor: tx-sender,
                confidence-level: confidence-level,
                premium-rate: (calculate-premium-rate risk-score),
                factors: {
                  industry-risk: industry-risk,
                  financial-risk: financial-risk,
                  operational-risk: operational-risk,
                  location-risk: location-risk,
                  compliance-risk: compliance-risk
                },
                valid-until: (+ stacks-block-height u8760) ;; valid for ~1 year
              }
            )
            (var-set total-assessments (+ (var-get total-assessments) u1))
            (ok {
              risk-score: risk-score,
              risk-category: risk-category,
              confidence-level: confidence-level
            })
          )
        )
        ERR_BUSINESS_NOT_FOUND
      )
    ERR_BUSINESS_NOT_FOUND
  )
)

(define-private (get-risk-category (risk-score uint))
  (if (< risk-score u300) "low"
   (if (< risk-score u500) "moderate-low"
    (if (< risk-score u700) "moderate"
     (if (< risk-score u850) "moderate-high" "high"))))
)

(define-private (calculate-confidence-level (business-id uint))
  (match (map-get? businesses { business-id: business-id })
    business
      (let (
        (data-completeness (+ (if (> (get annual-revenue business) u0) u20 u0)
                             (if (> (get years-in-operation business) u2) u20 u0)
                             (if (> (get employee-count business) u0) u20 u0)
                             (if (> (len (get industry business)) u0) u20 u0)
                             (if (> (len (get location business)) u0) u20 u0)))
      )
        (if (> data-completeness u80) u95
         (if (> data-completeness u60) u85
          (if (> data-completeness u40) u75 u65)))
      )
    u50
  )
)

(define-private (calculate-premium-rate (risk-score uint))
  (let ((base-rate (var-get base-premium-rate)))
    (+ base-rate (* risk-score u5)) ;; 5 basis points per risk point
  )
)

;; Premium Calculation Functions
(define-public (calculate-premium (business-id uint) (coverage-type (string-ascii 50)) 
                                 (coverage-amount uint))
  (match (map-get? risk-assessments { business-id: business-id })
    assessment
      (if (> (get valid-until assessment) stacks-block-height)
        (match (map-get? businesses { business-id: business-id })
          business
            (let (
              (risk-multiplier (get premium-rate assessment))
              (industry-adjustment (calculate-industry-risk (get industry business)))
              (location-adjustment (calculate-location-risk (get location business)))
              (size-adjustment (calculate-size-adjustment (get employee-count business)))
              (base-premium (/ (* coverage-amount (var-get base-premium-rate)) u10000))
              (adjusted-premium (/ (* base-premium 
                                    (+ u10000 risk-multiplier industry-adjustment 
                                       location-adjustment size-adjustment)) u40000))
            )
              (begin
                (map-set premium-calculations
                  { business-id: business-id, coverage-type: coverage-type }
                  {
                    base-premium: base-premium,
                    risk-adjusted-premium: adjusted-premium,
                    coverage-amount: coverage-amount,
                    calculated-date: stacks-block-height,
                    valid-until: (+ stacks-block-height u144), ;; valid for ~24 hours
                    calculation-factors: {
                      risk-multiplier: risk-multiplier,
                      industry-adjustment: industry-adjustment,
                      location-adjustment: location-adjustment,
                      size-adjustment: size-adjustment
                    }
                  }
                )
                (ok adjusted-premium)
              )
            )
          ERR_BUSINESS_NOT_FOUND
        )
        ERR_RISK_ASSESSMENT_FAILED
      )
    ERR_RISK_ASSESSMENT_FAILED
  )
)

(define-private (calculate-size-adjustment (employee-count uint))
  (if (< employee-count u5) u500      ;; +5% for very small
   (if (< employee-count u20) u200    ;; +2% for small
    (if (< employee-count u100) u0    ;; no adjustment for medium
     (if (< employee-count u500) u300 ;; +3% for large
      u500))))                       ;; +5% for very large
)

;; Risk Management Functions
(define-public (update-risk-factors (business-id uint))
  (if (is-business-owner business-id)
    (match (map-get? risk-assessments { business-id: business-id })
      current-assessment
        (let (
          (assessment-count (get-assessment-count business-id))
          (old-score (get risk-score current-assessment))
        )
          (match (conduct-risk-assessment business-id)
            new-assessment
              (begin
                (map-set risk-history
                  { business-id: business-id, assessment-number: (+ assessment-count u1) }
                  {
                    previous-score: old-score,
                    new-score: (get risk-score new-assessment),
                    change-reason: "periodic-update",
                    updated-date: stacks-block-height
                  }
                )
                (ok true)
              )
            error (err error)
          )
        )
      ERR_RISK_ASSESSMENT_FAILED
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-private (get-assessment-count (business-id uint))
  ;; Simplified count - in production would track more precisely
  u1
)

;; Compliance Functions
(define-public (update-compliance-record (business-id uint) (violations uint) 
                                        (certifications uint) (status (string-ascii 20)))
  (if (or (is-contract-owner) (is-business-owner business-id))
    (begin
      (map-set compliance-records
        { business-id: business-id }
        {
          regulatory-score: (calculate-regulatory-score violations certifications),
          last-compliance-check: stacks-block-height,
          violations: violations,
          certifications: certifications,
          compliance-status: status
        }
      )
      (ok true)
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-private (calculate-regulatory-score (violations uint) (certifications uint))
  (let (
    (penalty-score (* violations u15)) ;; 15 points per violation
    (bonus-score (* certifications u10)) ;; 10 points per certification
    (base-score u100)
  )
    (if (> penalty-score (+ base-score bonus-score)) u0
        (- (+ base-score bonus-score) penalty-score))
  )
)

;; Admin Functions
(define-public (set-industry-risk-multiplier (industry (string-ascii 50)) (multiplier uint))
  (if (is-contract-owner)
    (begin
      (map-set industry-risk-multipliers
        { industry: industry }
        { multiplier: multiplier }
      )
      (ok true)
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-public (set-location-risk-factor (location (string-ascii 100)) (risk-factor uint))
  (if (is-contract-owner)
    (if (and (> risk-factor u0) (< risk-factor u101))
      (begin
        (map-set location-risk-factors
          { location: location }
          { risk-factor: risk-factor }
        )
        (ok true)
      )
      ERR_INVALID_PARAMETERS
    )
    ERR_NOT_AUTHORIZED
  )
)

(define-public (update-platform-fee (new-rate uint))
  (if (is-contract-owner)
    (if (< new-rate u1000) ;; max 10%
      (begin
        (var-set platform-fee-rate new-rate)
        (ok true)
      )
      ERR_INVALID_PARAMETERS
    )
    ERR_NOT_AUTHORIZED
  )
)

;; Read-only Functions
(define-read-only (get-business-info (business-id uint))
  (map-get? businesses { business-id: business-id })
)

(define-read-only (get-risk-assessment (business-id uint))
  (map-get? risk-assessments { business-id: business-id })
)

(define-read-only (get-premium-calculation (business-id uint) (coverage-type (string-ascii 50)))
  (map-get? premium-calculations { business-id: business-id, coverage-type: coverage-type })
)

(define-read-only (get-risk-history (business-id uint) (assessment-number uint))
  (map-get? risk-history { business-id: business-id, assessment-number: assessment-number })
)

(define-read-only (get-compliance-record (business-id uint))
  (map-get? compliance-records { business-id: business-id })
)

(define-read-only (get-platform-stats)
  {
    total-businesses: (var-get total-businesses),
    total-assessments: (var-get total-assessments),
    platform-fee-rate: (var-get platform-fee-rate),
    base-premium-rate: (var-get base-premium-rate)
  }
)

(define-read-only (is-assessment-valid (business-id uint))
  (match (map-get? risk-assessments { business-id: business-id })
    assessment (> (get valid-until assessment) stacks-block-height)
    false
  )
)

;; Initialize default industry risk multipliers
(map-set industry-risk-multipliers { industry: "technology" } { multiplier: u6000 })
(map-set industry-risk-multipliers { industry: "manufacturing" } { multiplier: u8000 })
(map-set industry-risk-multipliers { industry: "retail" } { multiplier: u7000 })
(map-set industry-risk-multipliers { industry: "healthcare" } { multiplier: u9000 })
(map-set industry-risk-multipliers { industry: "finance" } { multiplier: u7500 })
(map-set industry-risk-multipliers { industry: "construction" } { multiplier: u9500 })
(map-set industry-risk-multipliers { industry: "professional-services" } { multiplier: u5500 })

