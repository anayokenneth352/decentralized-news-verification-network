;; Claim Verification Protocol
;; Decentralized fact-checking system with stake-weighted voting and reputation penalties

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-stake (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-claim-closed (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-invalid-rating (err u107))

(define-constant min-stake u1000000)
(define-constant voting-period u144) ;; blocks (~24 hours)
(define-constant consensus-threshold u70) ;; 70% agreement
(define-constant penalty-rate u20) ;; 20% stake penalty

;; Data Variables
(define-data-var claim-nonce uint u0)
(define-data-var verifier-nonce uint u0)

;; Data Maps
(define-map claims
  uint
  {
    submitter: principal,
    content-hash: (string-ascii 64),
    source-url: (string-ascii 256),
    category: (string-ascii 32),
    submission-block: uint,
    total-votes: uint,
    true-votes: uint,
    false-votes: uint,
    status: (string-ascii 16),
    truth-score: uint,
    confidence: uint,
    closed: bool
  }
)

(define-map verifiers
  principal
  {
    verifier-id: uint,
    expertise: (string-ascii 32),
    reputation-score: uint,
    total-verifications: uint,
    accurate-verifications: uint,
    stake-amount: uint,
    is-active: bool,
    registration-block: uint
  }
)

(define-map votes
  { claim-id: uint, verifier: principal }
  {
    vote: bool,
    stake-weight: uint,
    timestamp: uint,
    rationale-hash: (string-ascii 64)
  }
)

(define-map verifier-penalties
  principal
  {
    total-penalties: uint,
    last-penalty-block: uint,
    penalty-amount: uint
  }
)

;; Public Functions

;; Register as a verifier with expertise and stake
(define-public (register-verifier (expertise (string-ascii 32)) (stake-amount uint))
  (let
    (
      (verifier tx-sender)
      (current-nonce (var-get verifier-nonce))
    )
    (asserts! (>= stake-amount min-stake) err-insufficient-stake)
    (asserts! (is-none (map-get? verifiers verifier)) err-already-exists)
    
    (map-set verifiers verifier {
      verifier-id: current-nonce,
      expertise: expertise,
      reputation-score: u100,
      total-verifications: u0,
      accurate-verifications: u0,
      stake-amount: stake-amount,
      is-active: true,
      registration-block: stacks-block-height
    })
    
    (var-set verifier-nonce (+ current-nonce u1))
    (ok current-nonce)
  )
)

;; Submit a claim for verification
(define-public (submit-claim 
  (content-hash (string-ascii 64))
  (source-url (string-ascii 256))
  (category (string-ascii 32)))
  (let
    (
      (claim-id (var-get claim-nonce))
    )
    (map-set claims claim-id {
      submitter: tx-sender,
      content-hash: content-hash,
      source-url: source-url,
      category: category,
      submission-block: stacks-block-height,
      total-votes: u0,
      true-votes: u0,
      false-votes: u0,
      status: "pending",
      truth-score: u50,
      confidence: u0,
      closed: false
    })
    
    (var-set claim-nonce (+ claim-id u1))
    (ok claim-id)
  )
)

;; Cast verification vote on a claim
(define-public (cast-vote
  (claim-id uint)
  (vote-value bool)
  (rationale-hash (string-ascii 64)))
  (let
    (
      (verifier tx-sender)
      (verifier-data (unwrap! (map-get? verifiers verifier) err-not-found))
      (claim-data (unwrap! (map-get? claims claim-id) err-not-found))
      (vote-key { claim-id: claim-id, verifier: verifier })
    )
    (asserts! (get is-active verifier-data) err-unauthorized)
    (asserts! (not (get closed claim-data)) err-claim-closed)
    (asserts! (is-none (map-get? votes vote-key)) err-already-voted)
    (asserts! (<= (- stacks-block-height (get submission-block claim-data)) voting-period) err-claim-closed)
    
    (let
      (
        (stake-weight (get stake-amount verifier-data))
        (new-total-votes (+ (get total-votes claim-data) u1))
        (new-true-votes (if vote-value (+ (get true-votes claim-data) stake-weight) (get true-votes claim-data)))
        (new-false-votes (if vote-value (get false-votes claim-data) (+ (get false-votes claim-data) stake-weight)))
      )
      
      (map-set votes vote-key {
        vote: vote-value,
        stake-weight: stake-weight,
        timestamp: stacks-block-height,
        rationale-hash: rationale-hash
      })
      
      (map-set claims claim-id (merge claim-data {
        total-votes: new-total-votes,
        true-votes: new-true-votes,
        false-votes: new-false-votes
      }))
      
      (map-set verifiers verifier (merge verifier-data {
        total-verifications: (+ (get total-verifications verifier-data) u1)
      }))
      
      (ok true)
    )
  )
)

;; Close claim and calculate final truth score
(define-public (close-claim (claim-id uint))
  (let
    (
      (claim-data (unwrap! (map-get? claims claim-id) err-not-found))
    )
    (asserts! (not (get closed claim-data)) err-claim-closed)
    (asserts! (> (- stacks-block-height (get submission-block claim-data)) voting-period) err-claim-closed)
    
    (let
      (
        (total-weighted-votes (+ (get true-votes claim-data) (get false-votes claim-data)))
        (truth-percentage (if (> total-weighted-votes u0)
          (/ (* (get true-votes claim-data) u100) total-weighted-votes)
          u50))
        (final-status (if (>= truth-percentage consensus-threshold) "verified-true" "verified-false"))
        (confidence-level (get total-votes claim-data))
      )
      
      (map-set claims claim-id (merge claim-data {
        closed: true,
        status: final-status,
        truth-score: truth-percentage,
        confidence: confidence-level
      }))
      
      (ok { truth-score: truth-percentage, status: final-status })
    )
  )
)

;; Apply penalty to verifier for inaccurate verification
(define-public (apply-penalty (verifier principal) (claim-id uint))
  (let
    (
      (verifier-data (unwrap! (map-get? verifiers verifier) err-not-found))
      (claim-data (unwrap! (map-get? claims claim-id) err-not-found))
      (vote-data (unwrap! (map-get? votes { claim-id: claim-id, verifier: verifier }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get closed claim-data) err-claim-closed)
    
    (let
      (
        (consensus-vote (>= (get truth-score claim-data) consensus-threshold))
        (verifier-vote (get vote vote-data))
        (is-incorrect (not (is-eq consensus-vote verifier-vote)))
      )
      
      (if is-incorrect
        (let
          (
            (penalty-amount (/ (* (get stake-amount verifier-data) penalty-rate) u100))
            (new-stake (- (get stake-amount verifier-data) penalty-amount))
            (new-reputation (if (> (get reputation-score verifier-data) u10)
              (- (get reputation-score verifier-data) u10)
              u0))
          )
          
          (map-set verifiers verifier (merge verifier-data {
            stake-amount: new-stake,
            reputation-score: new-reputation
          }))
          
          (map-set verifier-penalties verifier {
            total-penalties: (+ (default-to u0 (get total-penalties (map-get? verifier-penalties verifier))) u1),
            last-penalty-block: stacks-block-height,
            penalty-amount: penalty-amount
          })
          
          (ok penalty-amount)
        )
        (ok u0)
      )
    )
  )
)

;; Update verifier reputation for accurate verification
(define-public (reward-accurate-verification (verifier principal) (claim-id uint))
  (let
    (
      (verifier-data (unwrap! (map-get? verifiers verifier) err-not-found))
      (claim-data (unwrap! (map-get? claims claim-id) err-not-found))
      (vote-data (unwrap! (map-get? votes { claim-id: claim-id, verifier: verifier }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (get closed claim-data) err-claim-closed)
    
    (let
      (
        (consensus-vote (>= (get truth-score claim-data) consensus-threshold))
        (verifier-vote (get vote vote-data))
        (is-correct (is-eq consensus-vote verifier-vote))
      )
      
      (if is-correct
        (begin
          (map-set verifiers verifier (merge verifier-data {
            accurate-verifications: (+ (get accurate-verifications verifier-data) u1),
            reputation-score: (+ (get reputation-score verifier-data) u5)
          }))
          (ok true)
        )
        (ok false)
      )
    )
  )
)

;; Read-Only Functions

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (map-get? claims claim-id)
)

;; Get verifier details
(define-read-only (get-verifier (verifier principal))
  (map-get? verifiers verifier)
)

;; Get vote details
(define-read-only (get-vote (claim-id uint) (verifier principal))
  (map-get? votes { claim-id: claim-id, verifier: verifier })
)

;; Get verifier penalty information
(define-read-only (get-verifier-penalties (verifier principal))
  (map-get? verifier-penalties verifier)
)

;; Get current claim nonce
(define-read-only (get-claim-nonce)
  (ok (var-get claim-nonce))
)

;; Get verifier accuracy rate
(define-read-only (get-verifier-accuracy (verifier principal))
  (match (map-get? verifiers verifier)
    verifier-data
      (let
        (
          (total (get total-verifications verifier-data))
          (accurate (get accurate-verifications verifier-data))
        )
        (ok (if (> total u0) (/ (* accurate u100) total) u0))
      )
    err-not-found
  )
)

