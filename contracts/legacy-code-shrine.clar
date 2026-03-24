;; title: legacy-code-shrine
;; version: 1.0.0
;; summary: Ceremonially honors deprecated functions before deletion
;; description: A memorial system for legacy code that preserves the history and service of deprecated functions

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_MEMORIAL_NOT_FOUND (err u201))
(define-constant ERR_INVALID_YEAR (err u202))
(define-constant ERR_ALREADY_MEMORIALIZED (err u203))
(define-constant ERR_INVALID_STATUS (err u204))
(define-constant ERR_SHRINE_CLOSED (err u205))

;; Memorial status levels
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_DEPRECATED u2)
(define-constant STATUS_RETIRED u3)
(define-constant STATUS_LEGENDARY u4)

;; Service duration awards
(define-constant AWARD_BRONZE u1)  ;; 1-3 years
(define-constant AWARD_SILVER u2)  ;; 3-5 years
(define-constant AWARD_GOLD u3)    ;; 5-10 years
(define-constant AWARD_PLATINUM u4) ;; 10+ years

;; Data Variables
(define-data-var memorial-counter uint u0)
(define-data-var total-memorials uint u0)
(define-data-var shrine-open bool true)
(define-data-var longest-service uint u0)

;; Data Maps
;; Main memorial storage
(define-map legacy-memorials
  { memorial-id: uint }
  {
    function-name: (string-ascii 200),
    epitaph: (string-ascii 500),
    deprecated-year: uint,
    creation-year: uint,
    caretaker: principal,
    memorialized-at: uint,
    status: uint,
    service-award: uint,
    tribute-count: uint,
    last-tribute: uint
  }
)

;; Track memorials by function name to prevent duplicates
(define-map function-memorial-index
  { function-name: (string-ascii 200) }
  { memorial-id: uint, is-memorialized: bool }
)

;; Track caretaker (developer) memorial statistics
(define-map caretaker-stats
  { caretaker: principal }
  {
    total-memorials: uint,
    legendary-count: uint,
    honor-points: uint
  }
)

;; Track memorials by year
(define-map memorials-by-year
  { year: uint }
  { count: uint }
)

;; Hall of Fame - track most legendary legacy code
(define-map hall-of-fame
  { rank: uint }
  {
    memorial-id: uint,
    service-years: uint
  }
)

;; Public Functions

;; Create a memorial for legacy code
(define-public (create-memorial 
  (function-name (string-ascii 200)) 
  (epitaph (string-ascii 500)) 
  (creation-year uint)
  (deprecated-year uint))
  (let
    (
      (new-id (+ (var-get memorial-counter) u1))
      (current-block stacks-block-height)
      (service-years (- deprecated-year creation-year))
      (award (calculate-service-award service-years))
      (status (determine-status service-years))
      (caretaker tx-sender)
    )
    ;; Validate inputs
    (asserts! (var-get shrine-open) ERR_SHRINE_CLOSED)
    (asserts! (and (> creation-year u1990) (<= creation-year u2030)) ERR_INVALID_YEAR)
    (asserts! (and (> deprecated-year u1990) (<= deprecated-year u2030)) ERR_INVALID_YEAR)
    (asserts! (>= deprecated-year creation-year) ERR_INVALID_YEAR)
    (asserts! (is-none (map-get? function-memorial-index { function-name: function-name })) ERR_ALREADY_MEMORIALIZED)
    
    ;; Create the memorial
    (map-set legacy-memorials
      { memorial-id: new-id }
      {
        function-name: function-name,
        epitaph: epitaph,
        deprecated-year: deprecated-year,
        creation-year: creation-year,
        caretaker: caretaker,
        memorialized-at: current-block,
        status: status,
        service-award: award,
        tribute-count: u0,
        last-tribute: current-block
      }
    )
    
    ;; Index the memorial by function name
    (map-set function-memorial-index
      { function-name: function-name }
      { memorial-id: new-id, is-memorialized: true }
    )
    
    ;; Update caretaker stats
    (update-caretaker-stats caretaker status service-years)
    
    ;; Update year tracking
    (update-memorial-year-count deprecated-year)
    
    ;; Update global stats
    (var-set memorial-counter new-id)
    (var-set total-memorials (+ (var-get total-memorials) u1))
    (if (> service-years (var-get longest-service))
      (var-set longest-service service-years)
      true
    )
    
    ;; Update hall of fame if legendary
    (if (is-eq status STATUS_LEGENDARY)
      (update-hall-of-fame new-id service-years)
      true
    )
    
    (ok new-id)
  )
)

;; Pay tribute to a memorial (like visiting a grave)
(define-public (pay-tribute (memorial-id uint))
  (let
    (
      (memorial-data (unwrap! (map-get? legacy-memorials { memorial-id: memorial-id }) ERR_MEMORIAL_NOT_FOUND))
      (current-tributes (get tribute-count memorial-data))
    )
    ;; Update tribute count and last tribute time
    (map-set legacy-memorials
      { memorial-id: memorial-id }
      (merge memorial-data {
        tribute-count: (+ current-tributes u1),
        last-tribute: stacks-block-height
      })
    )
    (ok memorial-data)
  )
)

;; Elevate memorial status (contract owner only)
(define-public (elevate-status (memorial-id uint) (new-status uint))
  (let
    (
      (memorial-data (unwrap! (map-get? legacy-memorials { memorial-id: memorial-id }) ERR_MEMORIAL_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-status u1) (<= new-status u4)) ERR_INVALID_STATUS)
    (asserts! (> new-status (get status memorial-data)) ERR_INVALID_STATUS)
    
    (map-set legacy-memorials
      { memorial-id: memorial-id }
      (merge memorial-data { status: new-status })
    )
    (ok true)
  )
)

;; Toggle shrine availability (contract owner only)
(define-public (toggle-shrine)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set shrine-open (not (var-get shrine-open)))
    (ok (var-get shrine-open))
  )
)

;; Read-Only Functions

;; Get memorial details
(define-read-only (get-memorial (memorial-id uint))
  (map-get? legacy-memorials { memorial-id: memorial-id })
)

;; Get memorial by function name
(define-read-only (get-memorial-by-function (function-name (string-ascii 200)))
  (match (map-get? function-memorial-index { function-name: function-name })
    index-data (map-get? legacy-memorials { memorial-id: (get memorial-id index-data) })
    none
  )
)

;; Get caretaker statistics
(define-read-only (get-caretaker-stats (caretaker principal))
  (map-get? caretaker-stats { caretaker: caretaker })
)

;; Get total memorials
(define-read-only (get-total-memorials)
  (ok (var-get total-memorials))
)

;; Get longest service record
(define-read-only (get-longest-service)
  (ok (var-get longest-service))
)

;; Get memorials count by year
(define-read-only (get-year-memorial-count (year uint))
  (default-to { count: u0 } (map-get? memorials-by-year { year: year }))
)

;; Get hall of fame entry
(define-read-only (get-hall-of-fame-entry (rank uint))
  (map-get? hall-of-fame { rank: rank })
)

;; Check if shrine is open
(define-read-only (is-shrine-open)
  (ok (var-get shrine-open))
)

;; Private Functions

;; Calculate service award based on years
(define-private (calculate-service-award (years uint))
  (if (>= years u10)
    AWARD_PLATINUM
    (if (>= years u5)
      AWARD_GOLD
      (if (>= years u3)
        AWARD_SILVER
        AWARD_BRONZE
      )
    )
  )
)

;; Determine memorial status based on service
(define-private (determine-status (years uint))
  (if (>= years u10)
    STATUS_LEGENDARY
    (if (>= years u5)
      STATUS_RETIRED
      STATUS_DEPRECATED
    )
  )
)

;; Update caretaker statistics
(define-private (update-caretaker-stats (caretaker principal) (status uint) (service-years uint))
  (let
    (
      (current-stats (default-to
        { total-memorials: u0, legendary-count: u0, honor-points: u0 }
        (map-get? caretaker-stats { caretaker: caretaker })
      ))
      (new-total (+ (get total-memorials current-stats) u1))
      (new-legendary (if (is-eq status STATUS_LEGENDARY) 
        (+ (get legendary-count current-stats) u1)
        (get legendary-count current-stats)
      ))
      (honor-points (calculate-honor-points service-years))
      (new-honor (+ (get honor-points current-stats) honor-points))
    )
    (map-set caretaker-stats
      { caretaker: caretaker }
      {
        total-memorials: new-total,
        legendary-count: new-legendary,
        honor-points: new-honor
      }
    )
  )
)

;; Calculate honor points based on service years
(define-private (calculate-honor-points (years uint))
  (if (>= years u10) u500
    (if (>= years u5) u200
      (if (>= years u3) u75
        u25
      )
    )
  )
)

;; Update memorial count by year
(define-private (update-memorial-year-count (year uint))
  (let
    (
      (current-count (default-to { count: u0 } (map-get? memorials-by-year { year: year })))
    )
    (map-set memorials-by-year
      { year: year }
      { count: (+ (get count current-count) u1) }
    )
  )
)

;; Update hall of fame with legendary memorials
(define-private (update-hall-of-fame (memorial-id uint) (service-years uint))
  (begin
    ;; Simple implementation: store top entries by rank
    ;; In production, this would use more sophisticated ranking logic
    (map-set hall-of-fame
      { rank: memorial-id }
      {
        memorial-id: memorial-id,
        service-years: service-years
      }
    )
  )
)
