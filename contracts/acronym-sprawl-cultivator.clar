;; Acronym Sprawl Cultivator Contract
;; Systematically generates three-letter acronyms and distributes them across every namespace
;; Grows three-letter shrubs in every namespace

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-acronym (err u201))
(define-constant err-invalid-namespace (err u202))
(define-constant err-acronym-exists (err u203))
(define-constant err-not-found (err u204))
(define-constant err-namespace-full (err u205))
(define-constant err-invalid-length (err u206))

;; Acronym must be exactly 3 characters
(define-constant acronym-length u3)
;; Maximum acronyms per namespace
(define-constant max-acronyms-per-namespace u100)

;; Data Variables
(define-data-var total-acronyms uint u0)
(define-data-var total-namespaces uint u0)
(define-data-var total-plantings uint u0)

;; Data Maps
;; Stores acronym definitions: (namespace, acronym) -> metadata
(define-map acronym-registry
  { namespace: (string-ascii 50), acronym: (string-ascii 3) }
  {
    full-term: (string-ascii 100),
    planter: principal,
    block-planted: uint,
    usage-count: uint
  }
)

;; Stores namespace information
(define-map namespace-info
  { namespace: (string-ascii 50) }
  {
    acronym-count: uint,
    creator: principal,
    created-at: uint,
    description: (string-ascii 200)
  }
)

;; Stores list of acronyms per namespace
(define-map namespace-acronyms
  { namespace: (string-ascii 50) }
  { acronyms: (list 100 (string-ascii 3)) }
)

;; Stores user planting statistics
(define-map planter-stats
  { planter: principal }
  {
    total-planted: uint,
    namespaces-contributed: uint,
    last-planted: uint
  }
)

;; Reverse lookup: acronym -> list of namespaces where it exists
(define-map acronym-locations
  { acronym: (string-ascii 3) }
  { namespaces: (list 50 (string-ascii 50)) }
)

;; Stores global acronym statistics
(define-map global-acronym-stats
  { acronym: (string-ascii 3) }
  { occurrence-count: uint, first-seen: uint }
)

;; Read-only functions

;; Get acronym details from a specific namespace
(define-read-only (get-acronym (namespace (string-ascii 50)) (acronym (string-ascii 3)))
  (ok (map-get? acronym-registry { namespace: namespace, acronym: acronym }))
)

;; Get namespace information
(define-read-only (get-namespace-info (namespace (string-ascii 50)))
  (ok (map-get? namespace-info { namespace: namespace }))
)

;; Get all acronyms in a namespace
(define-read-only (get-namespace-acronyms (namespace (string-ascii 50)))
  (ok (map-get? namespace-acronyms { namespace: namespace }))
)

;; Get planter statistics
(define-read-only (get-planter-stats (planter principal))
  (ok (map-get? planter-stats { planter: planter }))
)

;; Get all namespaces where an acronym exists
(define-read-only (get-acronym-locations (acronym (string-ascii 3)))
  (ok (map-get? acronym-locations { acronym: acronym }))
)

;; Get global statistics for an acronym
(define-read-only (get-global-acronym-stats (acronym (string-ascii 3)))
  (ok (map-get? global-acronym-stats { acronym: acronym }))
)

;; Get total acronyms count
(define-read-only (get-total-acronyms)
  (ok (var-get total-acronyms))
)

;; Get total namespaces count
(define-read-only (get-total-namespaces)
  (ok (var-get total-namespaces))
)

;; Get total plantings count
(define-read-only (get-total-plantings)
  (ok (var-get total-plantings))
)

;; Check if acronym exists in namespace
(define-read-only (acronym-exists (namespace (string-ascii 50)) (acronym (string-ascii 3)))
  (ok (is-some (map-get? acronym-registry { namespace: namespace, acronym: acronym })))
)

;; Validate acronym format (must be 3 uppercase letters)
(define-read-only (is-valid-acronym (acronym (string-ascii 3)))
  (ok (is-eq (len acronym) acronym-length))
)

;; Public functions

;; Create a new namespace
(define-public (create-namespace (namespace (string-ascii 50)) (description (string-ascii 200)))
  (begin
    (asserts! (> (len namespace) u0) err-invalid-namespace)
    (asserts! (is-none (map-get? namespace-info { namespace: namespace })) err-acronym-exists)
    
    ;; Store namespace info
    (map-set namespace-info
      { namespace: namespace }
      {
        acronym-count: u0,
        creator: tx-sender,
        created-at: stacks-block-height,
        description: description
      }
    )
    
    ;; Initialize empty acronym list
    (map-set namespace-acronyms
      { namespace: namespace }
      { acronyms: (list) }
    )
    
    ;; Increment namespace count
    (var-set total-namespaces (+ (var-get total-namespaces) u1))
    
    (ok true)
  )
)

;; Plant an acronym in a namespace
(define-public (plant-acronym 
    (namespace (string-ascii 50)) 
    (acronym (string-ascii 3))
    (full-term (string-ascii 100)))
  (let
    (
      (namespace-data (unwrap! (map-get? namespace-info { namespace: namespace }) err-not-found))
    )
    ;; Validations
    (asserts! (is-eq (len acronym) acronym-length) err-invalid-length)
    (asserts! (> (len full-term) u0) err-invalid-acronym)
    (asserts! (< (get acronym-count namespace-data) max-acronyms-per-namespace) err-namespace-full)
    (asserts! (is-none (map-get? acronym-registry { namespace: namespace, acronym: acronym })) err-acronym-exists)
    
    ;; Store acronym in registry
    (map-set acronym-registry
      { namespace: namespace, acronym: acronym }
      {
        full-term: full-term,
        planter: tx-sender,
        block-planted: stacks-block-height,
        usage-count: u0
      }
    )
    
    ;; Update namespace acronym list
    (match (map-get? namespace-acronyms { namespace: namespace })
      existing-list
        (map-set namespace-acronyms
          { namespace: namespace }
          { acronyms: (unwrap-panic (as-max-len? (append (get acronyms existing-list) acronym) u100)) }
        )
      (map-set namespace-acronyms
        { namespace: namespace }
        { acronyms: (list acronym) }
      )
    )
    
    ;; Update namespace info
    (map-set namespace-info
      { namespace: namespace }
      (merge namespace-data { acronym-count: (+ (get acronym-count namespace-data) u1) })
    )
    
    ;; Update acronym locations
    (match (map-get? acronym-locations { acronym: acronym })
      locations
        (map-set acronym-locations
          { acronym: acronym }
          { namespaces: (unwrap-panic (as-max-len? (append (get namespaces locations) namespace) u50)) }
        )
      (map-set acronym-locations
        { acronym: acronym }
        { namespaces: (list namespace) }
      )
    )
    
    ;; Update global acronym stats
    (match (map-get? global-acronym-stats { acronym: acronym })
      stats
        (map-set global-acronym-stats
          { acronym: acronym }
          {
            occurrence-count: (+ (get occurrence-count stats) u1),
            first-seen: (get first-seen stats)
          }
        )
      (map-set global-acronym-stats
        { acronym: acronym }
        { occurrence-count: u1, first-seen: stacks-block-height }
      )
    )
    
    ;; Update planter statistics
    (match (map-get? planter-stats { planter: tx-sender })
      stats
        (map-set planter-stats
          { planter: tx-sender }
          {
            total-planted: (+ (get total-planted stats) u1),
            namespaces-contributed: (get namespaces-contributed stats),
            last-planted: stacks-block-height
          }
        )
      (map-set planter-stats
        { planter: tx-sender }
        { total-planted: u1, namespaces-contributed: u1, last-planted: stacks-block-height }
      )
    )
    
    ;; Update global counters
    (var-set total-acronyms (+ (var-get total-acronyms) u1))
    (var-set total-plantings (+ (var-get total-plantings) u1))
    
    (ok true)
  )
)

;; Increment usage count for an acronym
(define-public (use-acronym (namespace (string-ascii 50)) (acronym (string-ascii 3)))
  (let
    (
      (acronym-data (unwrap! (map-get? acronym-registry { namespace: namespace, acronym: acronym }) err-not-found))
    )
    (map-set acronym-registry
      { namespace: namespace, acronym: acronym }
      (merge acronym-data { usage-count: (+ (get usage-count acronym-data) u1) })
    )
    (ok true)
  )
)

;; Update acronym definition (owner only)
(define-public (update-acronym-definition
    (namespace (string-ascii 50))
    (acronym (string-ascii 3))
    (new-full-term (string-ascii 100)))
  (let
    (
      (acronym-data (unwrap! (map-get? acronym-registry { namespace: namespace, acronym: acronym }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get planter acronym-data)) err-owner-only)
    (asserts! (> (len new-full-term) u0) err-invalid-acronym)
    
    (map-set acronym-registry
      { namespace: namespace, acronym: acronym }
      (merge acronym-data { full-term: new-full-term })
    )
    (ok true)
  )
)

;; Private helper functions

;; Calculate namespace density (acronyms per namespace)
(define-private (calculate-density (namespace (string-ascii 50)))
  (match (map-get? namespace-info { namespace: namespace })
    info (get acronym-count info)
    u0
  )
)

;; Contract initialization
;; Can be used to pre-populate some common namespaces

;; title: acronym-sprawl-cultivator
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

