;; title: todo-comment-archaeologist
;; version: 1.0.0
;; summary: Timestamps and preserves ancient TODO comments as historical artifacts
;; description: A decentralized archive for TODO comments that treats technical debt as archaeological treasures

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_TODO_NOT_FOUND (err u101))
(define-constant ERR_INVALID_YEAR (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_SIGNIFICANCE (err u104))

;; Significance levels for archaeological classification
(define-constant SIGNIFICANCE_MUNDANE u1)
(define-constant SIGNIFICANCE_NOTABLE u2)
(define-constant SIGNIFICANCE_SIGNIFICANT u3)
(define-constant SIGNIFICANCE_ANCIENT u4)
(define-constant SIGNIFICANCE_LEGENDARY u5)

;; Data Variables
(define-data-var todo-counter uint u0)
(define-data-var total-todos-archived uint u0)
(define-data-var oldest-todo-year uint u9999)
(define-data-var archaeology-enabled bool true)

;; Data Maps
;; Main TODO archive storage
(define-map todo-archive
  { todo-id: uint }
  {
    comment: (string-ascii 500),
    creation-year: uint,
    module-name: (string-ascii 100),
    archaeologist: principal,
    archived-at: uint,
    significance-level: uint,
    excavation-count: uint,
    last-viewed: uint
  }
)

;; Track TODOs by archaeologist (developer)
(define-map archaeologist-todos
  { archaeologist: principal }
  { 
    total-archived: uint,
    oldest-year: uint,
    reputation-score: uint
  }
)

;; Track TODOs by year for historical analysis
(define-map todos-by-year
  { year: uint }
  { count: uint }
)

;; Track module-specific TODO counts
(define-map module-todo-count
  { module: (string-ascii 100) }
  { count: uint }
)

;; Public Functions

;; Archive a new TODO comment
(define-public (archive-todo (comment (string-ascii 500)) (creation-year uint) (module-name (string-ascii 100)))
  (let
    (
      (new-id (+ (var-get todo-counter) u1))
      (current-block stacks-block-height)
      (significance (calculate-significance creation-year))
      (archaeologist tx-sender)
    )
    ;; Validate inputs
    (asserts! (and (> creation-year u1990) (<= creation-year u2030)) ERR_INVALID_YEAR)
    (asserts! (var-get archaeology-enabled) ERR_UNAUTHORIZED)
    
    ;; Store the TODO artifact
    (map-set todo-archive
      { todo-id: new-id }
      {
        comment: comment,
        creation-year: creation-year,
        module-name: module-name,
        archaeologist: archaeologist,
        archived-at: current-block,
        significance-level: significance,
        excavation-count: u0,
        last-viewed: current-block
      }
    )
    
    ;; Update archaeologist stats
    (update-archaeologist-stats archaeologist creation-year)
    
    ;; Update year tracking
    (update-year-count creation-year)
    
    ;; Update module tracking
    (update-module-count module-name)
    
    ;; Update global stats
    (var-set todo-counter new-id)
    (var-set total-todos-archived (+ (var-get total-todos-archived) u1))
    (if (< creation-year (var-get oldest-todo-year))
      (var-set oldest-todo-year creation-year)
      true
    )
    
    (ok new-id)
  )
)

;; Excavate (view) a TODO artifact
(define-public (excavate-todo (todo-id uint))
  (let
    (
      (todo-data (unwrap! (map-get? todo-archive { todo-id: todo-id }) ERR_TODO_NOT_FOUND))
      (current-count (get excavation-count todo-data))
    )
    ;; Update excavation count and last viewed
    (map-set todo-archive
      { todo-id: todo-id }
      (merge todo-data {
        excavation-count: (+ current-count u1),
        last-viewed: stacks-block-height
      })
    )
    (ok todo-data)
  )
)

;; Update significance level of a TODO (contract owner only)
(define-public (update-significance (todo-id uint) (new-significance uint))
  (let
    (
      (todo-data (unwrap! (map-get? todo-archive { todo-id: todo-id }) ERR_TODO_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-significance u1) (<= new-significance u5)) ERR_INVALID_SIGNIFICANCE)
    
    (map-set todo-archive
      { todo-id: todo-id }
      (merge todo-data { significance-level: new-significance })
    )
    (ok true)
  )
)

;; Toggle archaeology system (contract owner only)
(define-public (toggle-archaeology-system)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set archaeology-enabled (not (var-get archaeology-enabled)))
    (ok (var-get archaeology-enabled))
  )
)

;; Read-Only Functions

;; Get TODO details
(define-read-only (get-todo (todo-id uint))
  (map-get? todo-archive { todo-id: todo-id })
)

;; Get archaeologist stats
(define-read-only (get-archaeologist-stats (archaeologist principal))
  (map-get? archaeologist-todos { archaeologist: archaeologist })
)

;; Get total TODOs archived
(define-read-only (get-total-archived)
  (ok (var-get total-todos-archived))
)

;; Get oldest TODO year
(define-read-only (get-oldest-year)
  (ok (var-get oldest-todo-year))
)

;; Get TODOs count by year
(define-read-only (get-year-count (year uint))
  (default-to { count: u0 } (map-get? todos-by-year { year: year }))
)

;; Get module TODO count
(define-read-only (get-module-count (module (string-ascii 100)))
  (default-to { count: u0 } (map-get? module-todo-count { module: module }))
)

;; Check if archaeology is enabled
(define-read-only (is-archaeology-enabled)
  (ok (var-get archaeology-enabled))
)

;; Private Functions

;; Calculate significance based on age
(define-private (calculate-significance (creation-year uint))
  (let
    (
      (age (- u2024 creation-year))
    )
    (if (>= age u10)
      SIGNIFICANCE_LEGENDARY
      (if (>= age u7)
        SIGNIFICANCE_ANCIENT
        (if (>= age u5)
          SIGNIFICANCE_SIGNIFICANT
          (if (>= age u3)
            SIGNIFICANCE_NOTABLE
            SIGNIFICANCE_MUNDANE
          )
        )
      )
    )
  )
)

;; Update archaeologist statistics
(define-private (update-archaeologist-stats (archaeologist principal) (year uint))
  (let
    (
      (current-stats (default-to 
        { total-archived: u0, oldest-year: u9999, reputation-score: u0 }
        (map-get? archaeologist-todos { archaeologist: archaeologist })
      ))
      (new-total (+ (get total-archived current-stats) u1))
      (new-oldest (if (< year (get oldest-year current-stats)) year (get oldest-year current-stats)))
      (new-reputation (+ (get reputation-score current-stats) (calculate-reputation-points year)))
    )
    (map-set archaeologist-todos
      { archaeologist: archaeologist }
      {
        total-archived: new-total,
        oldest-year: new-oldest,
        reputation-score: new-reputation
      }
    )
  )
)

;; Calculate reputation points based on TODO age
(define-private (calculate-reputation-points (year uint))
  (let
    (
      (age (- u2024 year))
    )
    (if (>= age u10) u100
      (if (>= age u7) u50
        (if (>= age u5) u25
          (if (>= age u3) u10
            u5
          )
        )
      )
    )
  )
)

;; Update year count
(define-private (update-year-count (year uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? todos-by-year { year: year })))
    )
    (map-set todos-by-year
      { year: year }
      { count: (+ (get count current-count) u1) }
    )
  )
)

;; Update module count
(define-private (update-module-count (module (string-ascii 100)))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? module-todo-count { module: module })))
    )
    (map-set module-todo-count
      { module: module }
      { count: (+ (get count current-count) u1) }
    )
  )
)
