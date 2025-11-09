;; News Source Reputation System
;; Tracks publication accuracy and builds reputation scores for journalists and outlets

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-score (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-invalid-threshold (err u205))

(define-constant featured-threshold u85)
(define-constant warning-threshold u40)
(define-constant initial-reputation u50)
(define-constant max-reputation u100)
(define-constant reputation-decay-rate u2)

;; Data Variables
(define-data-var source-nonce uint u0)
(define-data-var article-nonce uint u0)
(define-data-var journalist-nonce uint u0)

;; Data Maps
(define-map news-sources
  principal
  {
    source-id: uint,
    source-name: (string-ascii 64),
    source-type: (string-ascii 32),
    reputation-score: uint,
    total-articles: uint,
    verified-accurate: uint,
    verified-inaccurate: uint,
    corrections-issued: uint,
    featured-status: bool,
    warning-label: bool,
    registration-block: uint,
    last-update-block: uint
  }
)

(define-map journalists
  principal
  {
    journalist-id: uint,
    name: (string-ascii 64),
    affiliated-source: principal,
    reputation-score: uint,
    articles-published: uint,
    accuracy-count: uint,
    inaccuracy-count: uint,
    is-verified: bool,
    registration-block: uint
  }
)

(define-map articles
  uint
  {
    author: principal,
    source: principal,
    content-hash: (string-ascii 64),
    publication-block: uint,
    verification-status: (string-ascii 32),
    accuracy-score: uint,
    correction-issued: bool,
    correction-hash: (string-ascii 64)
  }
)

(define-map transparency-reports
  principal
  {
    total-reports: uint,
    accurate-percentage: uint,
    correction-rate: uint,
    average-response-time: uint,
    last-report-block: uint
  }
)

(define-map reader-preferences
  principal
  {
    min-accuracy-threshold: uint,
    show-warnings: bool,
    filter-by-reputation: bool,
    preferred-categories: (string-ascii 128)
  }
)

;; Public Functions

;; Register a news source
(define-public (register-news-source 
  (source-name (string-ascii 64))
  (source-type (string-ascii 32)))
  (let
    (
      (source tx-sender)
      (current-nonce (var-get source-nonce))
    )
    (asserts! (is-none (map-get? news-sources source)) err-already-exists)
    
    (map-set news-sources source {
      source-id: current-nonce,
      source-name: source-name,
      source-type: source-type,
      reputation-score: initial-reputation,
      total-articles: u0,
      verified-accurate: u0,
      verified-inaccurate: u0,
      corrections-issued: u0,
      featured-status: false,
      warning-label: false,
      registration-block: stacks-block-height,
      last-update-block: stacks-block-height
    })
    
    (var-set source-nonce (+ current-nonce u1))
    (ok current-nonce)
  )
)

;; Register a journalist
(define-public (register-journalist
  (name (string-ascii 64))
  (affiliated-source principal))
  (let
    (
      (journalist tx-sender)
      (current-nonce (var-get journalist-nonce))
    )
    (asserts! (is-none (map-get? journalists journalist)) err-already-exists)
    (asserts! (is-some (map-get? news-sources affiliated-source)) err-not-found)
    
    (map-set journalists journalist {
      journalist-id: current-nonce,
      name: name,
      affiliated-source: affiliated-source,
      reputation-score: initial-reputation,
      articles-published: u0,
      accuracy-count: u0,
      inaccuracy-count: u0,
      is-verified: false,
      registration-block: stacks-block-height
    })
    
    (var-set journalist-nonce (+ current-nonce u1))
    (ok current-nonce)
  )
)

;; Publish an article
(define-public (publish-article
  (content-hash (string-ascii 64))
  (source principal))
  (let
    (
      (article-id (var-get article-nonce))
      (author tx-sender)
      (journalist-data (unwrap! (map-get? journalists author) err-not-found))
      (source-data (unwrap! (map-get? news-sources source) err-not-found))
    )
    (map-set articles article-id {
      author: author,
      source: source,
      content-hash: content-hash,
      publication-block: stacks-block-height,
      verification-status: "unverified",
      accuracy-score: u50,
      correction-issued: false,
      correction-hash: ""
    })
    
    (map-set journalists author (merge journalist-data {
      articles-published: (+ (get articles-published journalist-data) u1)
    }))
    
    (map-set news-sources source (merge source-data {
      total-articles: (+ (get total-articles source-data) u1),
      last-update-block: stacks-block-height
    }))
    
    (var-set article-nonce (+ article-id u1))
    (ok article-id)
  )
)

;; Update article verification status
(define-public (update-article-verification
  (article-id uint)
  (verification-status (string-ascii 32))
  (accuracy-score uint))
  (let
    (
      (article-data (unwrap! (map-get? articles article-id) err-not-found))
      (author (get author article-data))
      (source (get source article-data))
      (journalist-data (unwrap! (map-get? journalists author) err-not-found))
      (source-data (unwrap! (map-get? news-sources source) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= accuracy-score u100) err-invalid-score)
    
    (let
      (
        (is-accurate (>= accuracy-score u70))
      )
      
      (map-set articles article-id (merge article-data {
        verification-status: verification-status,
        accuracy-score: accuracy-score
      }))
      
      ;; Update journalist stats
      (map-set journalists author (merge journalist-data {
        accuracy-count: (if is-accurate (+ (get accuracy-count journalist-data) u1) (get accuracy-count journalist-data)),
        inaccuracy-count: (if is-accurate (get inaccuracy-count journalist-data) (+ (get inaccuracy-count journalist-data) u1))
      }))
      
      ;; Update source stats
      (map-set news-sources source (merge source-data {
        verified-accurate: (if is-accurate (+ (get verified-accurate source-data) u1) (get verified-accurate source-data)),
        verified-inaccurate: (if is-accurate (get verified-inaccurate source-data) (+ (get verified-inaccurate source-data) u1)),
        last-update-block: stacks-block-height
      }))
      
      (try! (update-source-reputation source))
      (try! (update-journalist-reputation author))
      
      (ok true)
    )
  )
)

;; Issue correction for article
(define-public (issue-correction
  (article-id uint)
  (correction-hash (string-ascii 64)))
  (let
    (
      (article-data (unwrap! (map-get? articles article-id) err-not-found))
      (source (get source article-data))
      (source-data (unwrap! (map-get? news-sources source) err-not-found))
    )
    (asserts! (is-eq tx-sender (get source article-data)) err-unauthorized)
    
    (map-set articles article-id (merge article-data {
      correction-issued: true,
      correction-hash: correction-hash
    }))
    
    (map-set news-sources source (merge source-data {
      corrections-issued: (+ (get corrections-issued source-data) u1),
      last-update-block: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Update source reputation based on performance
(define-public (update-source-reputation (source principal))
  (let
    (
      (source-data (unwrap! (map-get? news-sources source) err-not-found))
      (total (get total-articles source-data))
      (accurate (get verified-accurate source-data))
    )
    (if (> total u0)
      (let
        (
          (accuracy-rate (/ (* accurate u100) total))
          (new-reputation (if (> accuracy-rate u0) accuracy-rate initial-reputation))
          (should-feature (>= new-reputation featured-threshold))
          (should-warn (< new-reputation warning-threshold))
        )
        
        (map-set news-sources source (merge source-data {
          reputation-score: new-reputation,
          featured-status: should-feature,
          warning-label: should-warn,
          last-update-block: stacks-block-height
        }))
        
        (ok new-reputation)
      )
      (ok initial-reputation)
    )
  )
)

;; Update journalist reputation
(define-public (update-journalist-reputation (journalist principal))
  (let
    (
      (journalist-data (unwrap! (map-get? journalists journalist) err-not-found))
      (total (+ (get accuracy-count journalist-data) (get inaccuracy-count journalist-data)))
      (accurate (get accuracy-count journalist-data))
    )
    (if (> total u0)
      (let
        (
          (accuracy-rate (/ (* accurate u100) total))
          (new-reputation (if (> accuracy-rate u0) accuracy-rate initial-reputation))
        )
        
        (map-set journalists journalist (merge journalist-data {
          reputation-score: new-reputation,
          is-verified: (>= new-reputation featured-threshold)
        }))
        
        (ok new-reputation)
      )
      (ok initial-reputation)
    )
  )
)

;; Generate transparency report for source
(define-public (generate-transparency-report (source principal))
  (let
    (
      (source-data (unwrap! (map-get? news-sources source) err-not-found))
      (total (get total-articles source-data))
      (accurate (get verified-accurate source-data))
      (corrections (get corrections-issued source-data))
    )
    (let
      (
        (accuracy-pct (if (> total u0) (/ (* accurate u100) total) u0))
        (correction-rate (if (> total u0) (/ (* corrections u100) total) u0))
      )
      
      (map-set transparency-reports source {
        total-reports: total,
        accurate-percentage: accuracy-pct,
        correction-rate: correction-rate,
        average-response-time: u0,
        last-report-block: stacks-block-height
      })
      
      (ok { accuracy: accuracy-pct, corrections: correction-rate })
    )
  )
)

;; Set reader preferences
(define-public (set-reader-preferences
  (min-threshold uint)
  (show-warnings bool)
  (filter-reputation bool)
  (categories (string-ascii 128)))
  (begin
    (asserts! (<= min-threshold u100) err-invalid-threshold)
    
    (map-set reader-preferences tx-sender {
      min-accuracy-threshold: min-threshold,
      show-warnings: show-warnings,
      filter-by-reputation: filter-reputation,
      preferred-categories: categories
    })
    
    (ok true)
  )
)

;; Read-Only Functions

;; Get news source details
(define-read-only (get-news-source (source principal))
  (map-get? news-sources source)
)

;; Get journalist details
(define-read-only (get-journalist (journalist principal))
  (map-get? journalists journalist)
)

;; Get article details
(define-read-only (get-article (article-id uint))
  (map-get? articles article-id)
)

;; Get transparency report
(define-read-only (get-transparency-report (source principal))
  (map-get? transparency-reports source)
)

;; Get reader preferences
(define-read-only (get-reader-preferences (reader principal))
  (map-get? reader-preferences reader)
)

;; Check if source meets accuracy threshold
(define-read-only (meets-accuracy-threshold (source principal) (threshold uint))
  (match (map-get? news-sources source)
    source-data
      (ok (>= (get reputation-score source-data) threshold))
    err-not-found
  )
)

;; Get source accuracy rate
(define-read-only (get-source-accuracy-rate (source principal))
  (match (map-get? news-sources source)
    source-data
      (let
        (
          (total (get total-articles source-data))
          (accurate (get verified-accurate source-data))
        )
        (ok (if (> total u0) (/ (* accurate u100) total) u0))
      )
    err-not-found
  )
)

;; Get journalist accuracy rate
(define-read-only (get-journalist-accuracy-rate (journalist principal))
  (match (map-get? journalists journalist)
    journalist-data
      (let
        (
          (total (+ (get accuracy-count journalist-data) (get inaccuracy-count journalist-data)))
          (accurate (get accuracy-count journalist-data))
        )
        (ok (if (> total u0) (/ (* accurate u100) total) u0))
      )
    err-not-found
  )
)

;; Check if source has warning label
(define-read-only (has-warning-label (source principal))
  (match (map-get? news-sources source)
    source-data
      (ok (get warning-label source-data))
    err-not-found
  )
)

;; Check if source is featured
(define-read-only (is-featured (source principal))
  (match (map-get? news-sources source)
    source-data
      (ok (get featured-status source-data))
    err-not-found
  )
)

