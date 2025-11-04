;; Thesaurus Random Walk Contract
;; Performs lexical transformations that convert simple terms into elaborate alternatives
;; Strolls from 'user' to 'sentient-identifier' through semantic space

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-input (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-walk-limit-exceeded (err u104))
(define-constant err-invalid-step (err u105))

;; Maximum steps allowed in a random walk
(define-constant max-walk-steps u20)

;; Data Variables
(define-data-var total-walks uint u0)
(define-data-var total-transformations uint u0)

;; Data Maps
;; Stores the transformation rules: source-term -> target-term
(define-map transformation-rules
  { source: (string-ascii 50) }
  { target: (string-ascii 50), step-weight: uint }
)

;; Stores completed walks: walk-id -> walk-data
(define-map walk-registry
  { walk-id: uint }
  {
    origin: (string-ascii 50),
    destination: (string-ascii 50),
    steps: uint,
    walker: principal,
    block-height: uint
  }
)

;; Stores transformation history for each term
(define-map term-history
  { term: (string-ascii 50) }
  { transformation-count: uint, last-transformed: uint }
)

;; Stores reverse lookup: target -> list of sources
(define-map reverse-transformations
  { target: (string-ascii 50) }
  { sources: (list 10 (string-ascii 50)) }
)

;; Stores user walk statistics
(define-map user-statistics
  { user: principal }
  { total-walks: uint, total-steps: uint }
)

;; Read-only functions

;; Get transformation target for a source term
(define-read-only (get-transformation (source (string-ascii 50)))
  (ok (map-get? transformation-rules { source: source }))
)

;; Get walk details by ID
(define-read-only (get-walk-details (walk-id uint))
  (ok (map-get? walk-registry { walk-id: walk-id }))
)

;; Get term transformation history
(define-read-only (get-term-history (term (string-ascii 50)))
  (ok (map-get? term-history { term: term }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (ok (map-get? user-statistics { user: user }))
)

;; Get total walks count
(define-read-only (get-total-walks)
  (ok (var-get total-walks))
)

;; Get total transformations count
(define-read-only (get-total-transformations)
  (ok (var-get total-transformations))
)

;; Get reverse transformations (what terms lead to this target)
(define-read-only (get-reverse-transformations (target (string-ascii 50)))
  (ok (map-get? reverse-transformations { target: target }))
)

;; Check if transformation exists
(define-read-only (transformation-exists (source (string-ascii 50)))
  (ok (is-some (map-get? transformation-rules { source: source })))
)

;; Calculate walk complexity score based on steps and weights
(define-read-only (calculate-complexity (steps uint) (total-weight uint))
  (ok (* steps total-weight))
)

;; Public functions

;; Register a new transformation rule
(define-public (register-transformation 
    (source (string-ascii 50)) 
    (target (string-ascii 50)) 
    (weight uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> (len source) u0) err-invalid-input)
    (asserts! (> (len target) u0) err-invalid-input)
    (asserts! (> weight u0) err-invalid-input)
    (asserts! (is-none (map-get? transformation-rules { source: source })) err-already-exists)
    
    ;; Store transformation rule
    (map-set transformation-rules
      { source: source }
      { target: target, step-weight: weight }
    )
    
    ;; Update reverse transformations
    (match (map-get? reverse-transformations { target: target })
      existing-entry
        (map-set reverse-transformations
          { target: target }
          { sources: (unwrap-panic (as-max-len? (append (get sources existing-entry) source) u10)) }
        )
      (map-set reverse-transformations
        { target: target }
        { sources: (list source) }
      )
    )
    
    ;; Increment transformation count
    (var-set total-transformations (+ (var-get total-transformations) u1))
    
    (ok true)
  )
)

;; Perform a random walk from origin term
(define-public (start-walk (origin (string-ascii 50)) (max-steps uint))
  (let
    (
      (walk-id (+ (var-get total-walks) u1))
      (step-1 (get-next-step origin))
      (step-2 (if (and (> max-steps u1) (is-some step-1)) (get-next-step (unwrap-panic step-1)) none))
      (step-3 (if (and (> max-steps u2) (is-some step-2)) (get-next-step (unwrap-panic step-2)) none))
      (step-4 (if (and (> max-steps u3) (is-some step-3)) (get-next-step (unwrap-panic step-3)) none))
      (step-5 (if (and (> max-steps u4) (is-some step-4)) (get-next-step (unwrap-panic step-4)) none))
      (final-term (if (is-some step-5) (unwrap-panic step-5)
                    (if (is-some step-4) (unwrap-panic step-4)
                      (if (is-some step-3) (unwrap-panic step-3)
                        (if (is-some step-2) (unwrap-panic step-2)
                          (if (is-some step-1) (unwrap-panic step-1) origin))))))
      (actual-steps (if (is-some step-5) u5
                      (if (is-some step-4) u4
                        (if (is-some step-3) u3
                          (if (is-some step-2) u2
                            (if (is-some step-1) u1 u0))))))
    )
    (asserts! (> (len origin) u0) err-invalid-input)
    (asserts! (and (> max-steps u0) (<= max-steps max-walk-steps)) err-walk-limit-exceeded)
    
    ;; Register the completed walk
    (map-set walk-registry
      { walk-id: walk-id }
      {
        origin: origin,
        destination: final-term,
        steps: actual-steps,
        walker: tx-sender,
        block-height: stacks-block-height
      }
    )
    
    ;; Update user statistics
    (match (map-get? user-statistics { user: tx-sender })
      user-stats
        (map-set user-statistics
          { user: tx-sender }
          {
            total-walks: (+ (get total-walks user-stats) u1),
            total-steps: (+ (get total-steps user-stats) actual-steps)
          }
        )
      (map-set user-statistics
        { user: tx-sender }
        { total-walks: u1, total-steps: actual-steps }
      )
    )
    
    ;; Update term history for origin
    (match (map-get? term-history { term: origin })
      history
        (map-set term-history
          { term: origin }
          {
            transformation-count: (+ (get transformation-count history) u1),
            last-transformed: stacks-block-height
          }
        )
      (map-set term-history
        { term: origin }
        { transformation-count: u1, last-transformed: stacks-block-height }
      )
    )
    
    ;; Increment total walks
    (var-set total-walks walk-id)
    
    (ok { walk-id: walk-id, destination: final-term, steps: actual-steps })
  )
)

;; Private functions

;; Get next transformation step
(define-private (get-next-step (term (string-ascii 50)))
  (match (map-get? transformation-rules { source: term })
    transformation (some (get target transformation))
    none
  )
)

;; Initialize some default transformations
(define-private (initialize-defaults)
  (begin
    (try! (register-transformation "user" "entity" u1))
    (try! (register-transformation "entity" "agent" u2))
    (try! (register-transformation "agent" "actor" u3))
    (try! (register-transformation "actor" "performer" u2))
    (try! (register-transformation "performer" "executor" u3))
    (try! (register-transformation "executor" "implementer" u2))
    (try! (register-transformation "implementer" "sentient-identifier" u5))
    (ok true)
  )
)

;; Contract initialization
;; Uncomment below to initialize defaults on deployment
;; (initialize-defaults)

;; title: thesaurus-random-walk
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

