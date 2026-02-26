;; title: leaderboard
;; version: 1.0.0
;; summary: On-chain leaderboard with seasonal resets and rewards
;; description: Track player stats including wins, losses, points, streaks.
;;   Seasonal resets and top player reward distribution.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u500))
(define-constant ERR-NOT-FOUND (err u501))
(define-constant ERR-SEASON-ACTIVE (err u502))
(define-constant ERR-SEASON-ENDED (err u503))
(define-constant ERR-ALREADY-CLAIMED (err u504))
(define-constant ERR-NOT-ELIGIBLE (err u505))

(define-constant SEASON-LENGTH u4320) ;; ~30 days in blocks
(define-constant REWARD-POOL-PERCENT u10) ;; 10% of contract balance

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var current-season uint u1)
(define-data-var season-start-block uint block-height)

;; ============================================================
;; Data Maps
;; ============================================================

(define-map player-scores { player: principal, season: uint } {
  wins: uint,
  losses: uint,
  points: uint,
  current-streak: uint,
  best-streak: uint,
  battles-fought: uint
})

(define-map season-top-player uint {
  player: principal,
  points: uint
})

(define-map season-info uint {
  start-block: uint,
  end-block: uint,
  total-battles: uint,
  reward-distributed: bool
})

(define-map reward-claimed { player: principal, season: uint } bool)

;; ============================================================
;; Public Functions -- Record Stats
;; ============================================================

(define-public (record-win (player principal) (points uint))
  (let
    (
      (season (var-get current-season))
      (current (default-to
        { wins: u0, losses: u0, points: u0, current-streak: u0, best-streak: u0, battles-fought: u0 }
        (map-get? player-scores { player: player, season: season })))
      (new-streak (+ (get current-streak current) u1))
      (new-best (if (> new-streak (get best-streak current)) new-streak (get best-streak current)))
      (new-points (+ (get points current) points))
    )
    (asserts! (is-season-active) ERR-SEASON-ENDED)
    (map-set player-scores { player: player, season: season } {
      wins: (+ (get wins current) u1),
      losses: (get losses current),
      points: new-points,
      current-streak: new-streak,
      best-streak: new-best,
      battles-fought: (+ (get battles-fought current) u1)
    })
    (update-top-player player new-points season)
    (ok true)
  )
)

(define-public (record-loss (player principal))
  (let
    (
      (season (var-get current-season))
      (current (default-to
        { wins: u0, losses: u0, points: u0, current-streak: u0, best-streak: u0, battles-fought: u0 }
        (map-get? player-scores { player: player, season: season })))
    )
    (asserts! (is-season-active) ERR-SEASON-ENDED)
    (map-set player-scores { player: player, season: season } (merge current {
      losses: (+ (get losses current) u1),
      current-streak: u0,
      battles-fought: (+ (get battles-fought current) u1)
    }))
    (ok true)
  )
)

;; ============================================================
;; Season Management
;; ============================================================

(define-public (end-season)
  (let
    (
      (season (var-get current-season))
      (start (var-get season-start-block))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (>= block-height (+ start SEASON-LENGTH)) ERR-SEASON-ACTIVE)
    (map-set season-info season {
      start-block: start,
      end-block: block-height,
      total-battles: u0,
      reward-distributed: false
    })
    (var-set current-season (+ season u1))
    (var-set season-start-block block-height)
    (ok season)
  )
)

(define-public (claim-season-reward (season uint))
  (let
    (
      (top (unwrap! (map-get? season-top-player season) ERR-NOT-FOUND))
      (player (get player top))
      (already-claimed (default-to false (map-get? reward-claimed { player: player, season: season })))
      (balance (stx-get-balance (as-contract tx-sender)))
      (reward (/ (* balance REWARD-POOL-PERCENT) u100))
    )
    (asserts! (is-eq tx-sender player) ERR-NOT-ELIGIBLE)
    (asserts! (not already-claimed) ERR-ALREADY-CLAIMED)
    (asserts! (< season (var-get current-season)) ERR-SEASON-ACTIVE)
    (if (> reward u0)
      (try! (as-contract (stx-transfer? reward tx-sender player)))
      true
    )
    (map-set reward-claimed { player: player, season: season } true)
    (ok reward)
  )
)

;; ============================================================
;; Private Functions
;; ============================================================

(define-private (update-top-player (player principal) (points uint) (season uint))
  (let
    (
      (current-top (map-get? season-top-player season))
    )
    (match current-top
      top-data (if (> points (get points top-data))
                 (map-set season-top-player season { player: player, points: points })
                 false)
      (map-set season-top-player season { player: player, points: points })
    )
  )
)

(define-private (is-season-active)
  (< (- block-height (var-get season-start-block)) SEASON-LENGTH)
)

;; ============================================================
;; Read Only Functions
;; ============================================================

(define-read-only (get-player-score (player principal) (season uint))
  (default-to
    { wins: u0, losses: u0, points: u0, current-streak: u0, best-streak: u0, battles-fought: u0 }
    (map-get? player-scores { player: player, season: season }))
)

(define-read-only (get-current-season)
  (ok (var-get current-season))
)

(define-read-only (get-season-top (season uint))
  (map-get? season-top-player season)
)

(define-read-only (get-season-details (season uint))
  (map-get? season-info season)
)

(define-read-only (get-blocks-remaining)
  (let
    (
      (elapsed (- block-height (var-get season-start-block)))
    )
    (if (>= elapsed SEASON-LENGTH)
      (ok u0)
      (ok (- SEASON-LENGTH elapsed))
    )
  )
)

(define-read-only (has-claimed-reward (player principal) (season uint))
  (default-to false (map-get? reward-claimed { player: player, season: season }))
)
