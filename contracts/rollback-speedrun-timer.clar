;; title: rollback-speedrun-timer
;; version: 1.0.0
;; summary: Tracks deployment rollbacks and timing metrics
;; description: Measures how fast you can undo your mistakes by timing rollback operations,
;;              maintaining leaderboards, and tracking deployment success rates

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-ROLLBACK-NOT-FOUND (err u201))
(define-constant ERR-ROLLBACK-ALREADY-STARTED (err u202))
(define-constant ERR-ROLLBACK-NOT-STARTED (err u203))
(define-constant ERR-ROLLBACK-ALREADY-COMPLETED (err u204))
(define-constant ERR-INVALID-DEPLOYMENT (err u205))
(define-constant ERR-DEPLOYMENT-NOT-FOUND (err u206))
(define-constant ERR-INVALID-ENVIRONMENT (err u207))
(define-constant MAX-DESCRIPTION-LENGTH u256)
(define-constant BRONZE-THRESHOLD u300) ;; 5 minutes
(define-constant SILVER-THRESHOLD u180) ;; 3 minutes
(define-constant GOLD-THRESHOLD u60)    ;; 1 minute

;; Data Variables
(define-data-var total-rollbacks uint u0)
(define-data-var total-deployments uint u0)
(define-data-var fastest-rollback-time uint u999999)
(define-data-var fastest-rollback-engineer (optional principal) none)
(define-data-var global-success-rate uint u100)

;; Data Maps
(define-map rollback-timers
  uint
  {
    deployment-id: uint,
    engineer: principal,
    start-time: uint,
    end-time: (optional uint),
    duration: (optional uint),
    completed: bool,
    reason: (string-ascii 256),
    environment: (string-ascii 50)
  }
)

(define-map deployment-records
  uint
  {
    engineer: principal,
    timestamp: uint,
    environment: (string-ascii 50),
    success: bool,
    rolled-back: bool,
    rollback-id: (optional uint),
    description: (string-ascii 256)
  }
)

(define-map engineer-rollback-stats
  principal
  {
    total-rollbacks: uint,
    total-deployments: uint,
    fastest-rollback: (optional uint),
    average-rollback-time: uint,
    total-rollback-time: uint,
    medals: { gold: uint, silver: uint, bronze: uint },
    success-rate: uint
  }
)

(define-map leaderboard-rankings
  uint
  {
    engineer: principal,
    best-time: uint,
    rank-score: uint
  }
)

(define-map environment-stats
  (string-ascii 50)
  {
    total-deployments: uint,
    successful-deployments: uint,
    total-rollbacks: uint,
    average-rollback-time: uint
  }
)

;; Private Functions
(define-private (calculate-duration (start uint) (end uint))
  (if (>= end start)
    (- end start)
    u0
  )
)

(define-private (award-medal (duration uint))
  (if (<= duration GOLD-THRESHOLD)
    { gold: u1, silver: u0, bronze: u0 }
    (if (<= duration SILVER-THRESHOLD)
      { gold: u0, silver: u1, bronze: u0 }
      (if (<= duration BRONZE-THRESHOLD)
        { gold: u0, silver: u0, bronze: u1 }
        { gold: u0, silver: u0, bronze: u0 }
      )
    )
  )
)

(define-private (update-engineer-rollback-stats (engineer principal) (duration uint))
  (let (
    (stats (default-to
      {
        total-rollbacks: u0,
        total-deployments: u0,
        fastest-rollback: none,
        average-rollback-time: u0,
        total-rollback-time: u0,
        medals: { gold: u0, silver: u0, bronze: u0 },
        success-rate: u100
      }
      (map-get? engineer-rollback-stats engineer)
    ))
    (new-rollback-count (+ (get total-rollbacks stats) u1))
    (new-total-time (+ (get total-rollback-time stats) duration))
    (medal (award-medal duration))
    (current-medals (get medals stats))
  )
    (map-set engineer-rollback-stats engineer
      (merge stats {
        total-rollbacks: new-rollback-count,
        fastest-rollback: (match (get fastest-rollback stats)
          current-fastest (if (< duration current-fastest)
            (some duration)
            (some current-fastest)
          )
          (some duration)
        ),
        average-rollback-time: (/ new-total-time new-rollback-count),
        total-rollback-time: new-total-time,
        medals: {
          gold: (+ (get gold current-medals) (get gold medal)),
          silver: (+ (get silver current-medals) (get silver medal)),
          bronze: (+ (get bronze current-medals) (get bronze medal))
        }
      })
    )
  )
)

(define-private (update-environment-stats (environment (string-ascii 50)) (rollback-time uint))
  (let (
    (stats (default-to
      { total-deployments: u0, successful-deployments: u0, total-rollbacks: u0, average-rollback-time: u0 }
      (map-get? environment-stats environment)
    ))
    (new-rollback-count (+ (get total-rollbacks stats) u1))
    (current-total-time (* (get average-rollback-time stats) (get total-rollbacks stats)))
    (new-total-time (+ current-total-time rollback-time))
  )
    (map-set environment-stats environment
      (merge stats {
        total-rollbacks: new-rollback-count,
        average-rollback-time: (/ new-total-time new-rollback-count)
      })
    )
  )
)

(define-private (update-global-fastest (duration uint) (engineer principal))
  (begin
    (if (< duration (var-get fastest-rollback-time))
      (begin
        (var-set fastest-rollback-time duration)
        (var-set fastest-rollback-engineer (some engineer))
      )
      false
    )
  )
)

;; Public Functions
(define-public (create-deployment (environment (string-ascii 50)) (description (string-ascii 256)))
  (let (
    (deployment-id (+ (var-get total-deployments) u1))
    (caller tx-sender)
  )
    (map-set deployment-records deployment-id {
      engineer: caller,
      timestamp: stacks-block-height,
      environment: environment,
      success: true,
      rolled-back: false,
      rollback-id: none,
      description: description
    })
    
    (let (
      (env-stats (default-to
        { total-deployments: u0, successful-deployments: u0, total-rollbacks: u0, average-rollback-time: u0 }
        (map-get? environment-stats environment)
      ))
    )
      (map-set environment-stats environment
        (merge env-stats {
          total-deployments: (+ (get total-deployments env-stats) u1),
          successful-deployments: (+ (get successful-deployments env-stats) u1)
        })
      )
    )
    
    (var-set total-deployments deployment-id)
    (ok deployment-id)
  )
)

(define-public (start-rollback (deployment-id uint) (reason (string-ascii 256)))
  (let (
    (caller tx-sender)
    (rollback-id (+ (var-get total-rollbacks) u1))
    (deployment (unwrap! (map-get? deployment-records deployment-id) ERR-DEPLOYMENT-NOT-FOUND))
  )
    (asserts! (not (get rolled-back deployment)) ERR-ROLLBACK-ALREADY-STARTED)
    
    (map-set rollback-timers rollback-id {
      deployment-id: deployment-id,
      engineer: caller,
      start-time: stacks-block-height,
      end-time: none,
      duration: none,
      completed: false,
      reason: reason,
      environment: (get environment deployment)
    })
    
    (map-set deployment-records deployment-id
      (merge deployment {
        rolled-back: true,
        rollback-id: (some rollback-id),
        success: false
      })
    )
    
    (var-set total-rollbacks rollback-id)
    (ok rollback-id)
  )
)

(define-public (complete-rollback (rollback-id uint))
  (let (
    (caller tx-sender)
    (rollback (unwrap! (map-get? rollback-timers rollback-id) ERR-ROLLBACK-NOT-FOUND))
    (duration (calculate-duration (get start-time rollback) stacks-block-height))
  )
    (asserts! (is-eq caller (get engineer rollback)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed rollback)) ERR-ROLLBACK-ALREADY-COMPLETED)
    
    (map-set rollback-timers rollback-id
      (merge rollback {
        end-time: (some stacks-block-height),
        duration: (some duration),
        completed: true
      })
    )
    
    (update-engineer-rollback-stats caller duration)
    (update-environment-stats (get environment rollback) duration)
    (update-global-fastest duration caller)
    
    (ok duration)
  )
)

(define-public (cancel-rollback (rollback-id uint))
  (let (
    (caller tx-sender)
    (rollback (unwrap! (map-get? rollback-timers rollback-id) ERR-ROLLBACK-NOT-FOUND))
  )
    (asserts! (or (is-eq caller (get engineer rollback)) (is-eq caller CONTRACT-OWNER)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed rollback)) ERR-ROLLBACK-ALREADY-COMPLETED)
    
    (let (
      (deployment (unwrap! (map-get? deployment-records (get deployment-id rollback)) ERR-DEPLOYMENT-NOT-FOUND))
    )
      (map-set deployment-records (get deployment-id rollback)
        (merge deployment {
          rolled-back: false,
          rollback-id: none,
          success: true
        })
      )
    )
    
    (ok true)
  )
)

;; Read-Only Functions
(define-read-only (get-rollback-details (rollback-id uint))
  (ok (map-get? rollback-timers rollback-id))
)

(define-read-only (get-deployment-details (deployment-id uint))
  (ok (map-get? deployment-records deployment-id))
)

(define-read-only (get-engineer-stats (engineer principal))
  (ok (map-get? engineer-rollback-stats engineer))
)

(define-read-only (get-environment-stats (environment (string-ascii 50)))
  (ok (map-get? environment-stats environment))
)

(define-read-only (get-leaderboard-entry (rank uint))
  (ok (map-get? leaderboard-rankings rank))
)

(define-read-only (get-total-rollbacks)
  (ok (var-get total-rollbacks))
)

(define-read-only (get-total-deployments)
  (ok (var-get total-deployments))
)

(define-read-only (get-fastest-rollback)
  (ok {
    time: (var-get fastest-rollback-time),
    engineer: (var-get fastest-rollback-engineer)
  })
)

(define-read-only (get-global-success-rate)
  (ok (var-get global-success-rate))
)

(define-read-only (calculate-engineer-rank-score (engineer principal))
  (match (map-get? engineer-rollback-stats engineer)
    stats
      (let (
        (medals (get medals stats))
        (score (+ 
          (* (get gold medals) u100)
          (* (get silver medals) u50)
          (* (get bronze medals) u25)
        ))
      )
        (ok score)
      )
    (ok u0)
  )
)

