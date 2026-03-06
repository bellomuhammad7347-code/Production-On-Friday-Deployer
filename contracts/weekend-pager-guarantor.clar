;; title: weekend-pager-guarantor
;; version: 1.0.0
;; summary: Manages weekend pager duty assignments and incident tracking
;; description: Ensures maximum chaos during off-hours by tracking who's on call,
;;              managing pager duty assignments, and recording incident responses

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-ON-CALL (err u101))
(define-constant ERR-NOT-ON-CALL (err u102))
(define-constant ERR-INVALID-DURATION (err u103))
(define-constant ERR-NO-ACTIVE-DUTY (err u104))
(define-constant ERR-ENGINEER-NOT-FOUND (err u105))
(define-constant ERR-INVALID-SEVERITY (err u106))
(define-constant ERR-INCIDENT-NOT-FOUND (err u107))
(define-constant MIN-DUTY-HOURS u1)
(define-constant MAX-DUTY-HOURS u672) ;; 4 weeks
(define-constant MAX-SEVERITY-LEVEL u5)

;; Data Variables
(define-data-var current-on-call (optional principal) none)
(define-data-var duty-rotation-counter uint u0)
(define-data-var total-incidents uint u0)
(define-data-var emergency-mode bool false)

;; Data Maps
(define-map on-call-engineers
  principal
  {
    duty-hours: uint,
    start-time: uint,
    end-time: uint,
    is-active: bool,
    total-shifts: uint,
    incidents-handled: uint
  }
)

(define-map incident-records
  uint
  {
    engineer: principal,
    severity: uint,
    timestamp: uint,
    resolved: bool,
    resolution-time: (optional uint),
    description: (string-ascii 256)
  }
)

(define-map engineer-stats
  principal
  {
    total-duty-hours: uint,
    total-incidents: uint,
    fastest-resolution: (optional uint),
    average-resolution: uint,
    reliability-score: uint
  }
)

(define-map duty-history
  { engineer: principal, shift-id: uint }
  {
    start-block: uint,
    end-block: uint,
    incidents: uint,
    emergency-calls: uint
  }
)

;; Private Functions
(define-private (calculate-resolution-time (start uint) (end uint))
  (if (>= end start)
    (- end start)
    u0
  )
)

(define-private (update-engineer-stats (engineer principal) (resolution-time uint))
  (let (
    (stats (default-to
      { total-duty-hours: u0, total-incidents: u0, fastest-resolution: none,
        average-resolution: u0, reliability-score: u100 }
      (map-get? engineer-stats engineer)
    ))
    (new-incident-count (+ (get total-incidents stats) u1))
    (new-fastest (match (get fastest-resolution stats)
      current-fastest (if (< resolution-time current-fastest)
        (some resolution-time)
        (some current-fastest)
      )
      (some resolution-time)
    ))
  )
    (map-set engineer-stats engineer
      (merge stats {
        total-incidents: new-incident-count,
        fastest-resolution: new-fastest,
        average-resolution: (/ (+ (* (get average-resolution stats) (get total-incidents stats)) resolution-time) new-incident-count)
      })
    )
  )
)

(define-private (is-valid-severity (severity uint))
  (and (>= severity u1) (<= severity MAX-SEVERITY-LEVEL))
)

;; Public Functions
(define-public (register-on-call (duration-hours uint))
  (let (
    (caller tx-sender)
    (current-block stacks-block-height)
    (existing-duty (map-get? on-call-engineers caller))
  )
    (asserts! (and (>= duration-hours MIN-DUTY-HOURS) (<= duration-hours MAX-DUTY-HOURS)) ERR-INVALID-DURATION)
    (asserts! (is-none (var-get current-on-call)) ERR-ALREADY-ON-CALL)
    
    (let (
      (shift-count (match existing-duty
        duty (+ (get total-shifts duty) u1)
        u1
      ))
    )
      (map-set on-call-engineers caller {
        duty-hours: duration-hours,
        start-time: current-block,
        end-time: (+ current-block duration-hours),
        is-active: true,
        total-shifts: shift-count,
        incidents-handled: u0
      })
      
      (var-set current-on-call (some caller))
      (var-set duty-rotation-counter (+ (var-get duty-rotation-counter) u1))
      
      (map-set duty-history
        { engineer: caller, shift-id: shift-count }
        {
          start-block: current-block,
          end-block: (+ current-block duration-hours),
          incidents: u0,
          emergency-calls: u0
        }
      )
      
      (ok true)
    )
  )
)

(define-public (end-duty)
  (let (
    (caller tx-sender)
    (duty-info (unwrap! (map-get? on-call-engineers caller) ERR-NOT-ON-CALL))
  )
    (asserts! (get is-active duty-info) ERR-NOT-ON-CALL)
    (asserts! (is-eq (var-get current-on-call) (some caller)) ERR-NOT-AUTHORIZED)
    
    (map-set on-call-engineers caller
      (merge duty-info { is-active: false })
    )
    
    (var-set current-on-call none)
    (ok true)
  )
)

(define-public (report-incident (severity uint) (description (string-ascii 256)))
  (let (
    (caller tx-sender)
    (incident-id (+ (var-get total-incidents) u1))
    (on-call (unwrap! (var-get current-on-call) ERR-NO-ACTIVE-DUTY))
    (duty-info (unwrap! (map-get? on-call-engineers on-call) ERR-NO-ACTIVE-DUTY))
  )
    (asserts! (is-valid-severity severity) ERR-INVALID-SEVERITY)
    
    (map-set incident-records incident-id {
      engineer: on-call,
      severity: severity,
      timestamp: stacks-block-height,
      resolved: false,
      resolution-time: none,
      description: description
    })
    
    (map-set on-call-engineers on-call
      (merge duty-info {
        incidents-handled: (+ (get incidents-handled duty-info) u1)
      })
    )
    
    (var-set total-incidents incident-id)
    (ok incident-id)
  )
)

(define-public (resolve-incident (incident-id uint))
  (let (
    (caller tx-sender)
    (incident (unwrap! (map-get? incident-records incident-id) ERR-INCIDENT-NOT-FOUND))
    (resolution-time (calculate-resolution-time (get timestamp incident) stacks-block-height))
  )
    (asserts! (is-eq caller (get engineer incident)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get resolved incident)) ERR-NOT-AUTHORIZED)
    
    (map-set incident-records incident-id
      (merge incident {
        resolved: true,
        resolution-time: (some resolution-time)
      })
    )
    
    (update-engineer-stats caller resolution-time)
    (ok resolution-time)
  )
)

(define-public (toggle-emergency-mode)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set emergency-mode (not (var-get emergency-mode)))
    (ok (var-get emergency-mode))
  )
)

;; Read-Only Functions
(define-read-only (get-current-on-call)
  (ok (var-get current-on-call))
)

(define-read-only (get-engineer-duty-info (engineer principal))
  (ok (map-get? on-call-engineers engineer))
)

(define-read-only (get-incident-details (incident-id uint))
  (ok (map-get? incident-records incident-id))
)

(define-read-only (get-engineer-statistics (engineer principal))
  (ok (map-get? engineer-stats engineer))
)

(define-read-only (get-duty-history (engineer principal) (shift-id uint))
  (ok (map-get? duty-history { engineer: engineer, shift-id: shift-id }))
)

(define-read-only (get-total-incidents)
  (ok (var-get total-incidents))
)

(define-read-only (get-rotation-counter)
  (ok (var-get duty-rotation-counter))
)

(define-read-only (is-emergency-mode)
  (ok (var-get emergency-mode))
)

(define-read-only (is-engineer-on-duty (engineer principal))
  (match (map-get? on-call-engineers engineer)
    duty-info (ok (get is-active duty-info))
    (ok false)
  )
)

