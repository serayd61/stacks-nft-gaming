;; title: battle-arena
;; version: 1.0.0
;; summary: PvP battle system with STX wagers
;; description: Create and accept challenges, battle resolution using attributes
;;   plus block-height randomness. Wager STX on battles. Win/loss tracking.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-NOT-FOUND (err u201))
(define-constant ERR-SELF-BATTLE (err u203))
(define-constant ERR-CHALLENGE-EXPIRED (err u204))
(define-constant ERR-INSUFFICIENT-WAGER (err u205))
(define-constant ERR-INVALID-STATUS (err u206))
(define-constant ERR-NO-ATTRIBUTES (err u207))

(define-constant CHALLENGE-EXPIRY u144) ;; ~24 hours in blocks
(define-constant MIN-WAGER u1000000) ;; 1 STX minimum
(define-constant PLATFORM-FEE u5) ;; 5% fee

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var challenge-nonce uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

;; status: 0=open, 1=accepted, 2=resolved, 3=cancelled
(define-map challenges uint {
  challenger: principal,
  opponent: (optional principal),
  challenger-nft: uint,
  opponent-nft: uint,
  wager: uint,
  status: uint,
  created-at: uint,
  winner: (optional principal)
})

(define-map player-stats principal {
  wins: uint,
  losses: uint,
  total-earned: uint,
  total-wagered: uint
})

(define-map active-challenge principal uint)

;; ============================================================
;; Public Functions
;; ============================================================

(define-public (create-challenge (nft-id uint) (wager uint) (target (optional principal)))
  (let
    (
      (challenge-id (+ (var-get challenge-nonce) u1))
    )
    (asserts! (>= wager MIN-WAGER) ERR-INSUFFICIENT-WAGER)
    (match target
      opponent-addr (asserts! (not (is-eq tx-sender opponent-addr)) ERR-SELF-BATTLE)
      true
    )
    (try! (stx-transfer? wager tx-sender (as-contract tx-sender)))
    (map-set challenges challenge-id {
      challenger: tx-sender,
      opponent: target,
      challenger-nft: nft-id,
      opponent-nft: u0,
      wager: wager,
      status: u0,
      created-at: block-height,
      winner: none
    })
    (map-set active-challenge tx-sender challenge-id)
    (var-set challenge-nonce challenge-id)
    (ok challenge-id)
  )
)

(define-public (accept-challenge (challenge-id uint) (nft-id uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR-NOT-FOUND))
      (wager (get wager challenge))
    )
    (asserts! (is-eq (get status challenge) u0) ERR-INVALID-STATUS)
    (asserts! (not (is-eq tx-sender (get challenger challenge))) ERR-SELF-BATTLE)
    (asserts! (<= (- block-height (get created-at challenge)) CHALLENGE-EXPIRY) ERR-CHALLENGE-EXPIRED)
    (match (get opponent challenge)
      target (asserts! (is-eq tx-sender target) ERR-NOT-AUTHORIZED)
      true
    )
    (try! (stx-transfer? wager tx-sender (as-contract tx-sender)))
    (map-set challenges challenge-id (merge challenge {
      opponent: (some tx-sender),
      opponent-nft: nft-id,
      status: u1
    }))
    (map-set active-challenge tx-sender challenge-id)
    (ok true)
  )
)

(define-public (resolve-battle (challenge-id uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR-NOT-FOUND))
      (challenger-addr (get challenger challenge))
      (opponent-addr (unwrap! (get opponent challenge) ERR-NOT-FOUND))
      (wager (get wager challenge))
      (total-pot (* wager u2))
      (fee (/ (* total-pot PLATFORM-FEE) u100))
      (prize (- total-pot fee))
      (challenger-power (unwrap! (get-battle-power (get challenger-nft challenge)) ERR-NO-ATTRIBUTES))
      (opponent-power (unwrap! (get-battle-power (get opponent-nft challenge)) ERR-NO-ATTRIBUTES))
      (random-factor (mod block-height u20))
      (challenger-score (+ challenger-power random-factor))
      (opponent-score (+ opponent-power (mod (+ block-height u7) u20)))
      (winner-addr (if (>= challenger-score opponent-score) challenger-addr opponent-addr))
      (loser-addr (if (>= challenger-score opponent-score) opponent-addr challenger-addr))
    )
    (asserts! (is-eq (get status challenge) u1) ERR-INVALID-STATUS)
    (try! (as-contract (stx-transfer? prize tx-sender winner-addr)))
    (try! (as-contract (stx-transfer? fee tx-sender CONTRACT-OWNER)))
    (map-set challenges challenge-id (merge challenge {
      status: u2,
      winner: (some winner-addr)
    }))
    (update-stats winner-addr true prize wager)
    (update-stats loser-addr false u0 wager)
    (ok winner-addr)
  )
)

(define-public (cancel-challenge (challenge-id uint))
  (let
    (
      (challenge (unwrap! (map-get? challenges challenge-id) ERR-NOT-FOUND))
      (wager (get wager challenge))
    )
    (asserts! (is-eq tx-sender (get challenger challenge)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status challenge) u0) ERR-INVALID-STATUS)
    (try! (as-contract (stx-transfer? wager tx-sender (get challenger challenge))))
    (map-set challenges challenge-id (merge challenge { status: u3 }))
    (ok true)
  )
)

;; ============================================================
;; Private Functions
;; ============================================================

(define-private (get-battle-power (nft-id uint))
  (match (contract-call? .game-nft get-character-attributes nft-id)
    attrs (some (+ (+ (get strength attrs) (get defense attrs))
                   (+ (get speed attrs) (get luck attrs))))
    none
  )
)

(define-private (update-stats (player principal) (is-win bool) (earned uint) (wagered uint))
  (let
    (
      (current (default-to { wins: u0, losses: u0, total-earned: u0, total-wagered: u0 }
                (map-get? player-stats player)))
    )
    (map-set player-stats player {
      wins: (if is-win (+ (get wins current) u1) (get wins current)),
      losses: (if is-win (get losses current) (+ (get losses current) u1)),
      total-earned: (+ (get total-earned current) earned),
      total-wagered: (+ (get total-wagered current) wagered)
    })
  )
)

;; ============================================================
;; Read Only Functions
;; ============================================================

(define-read-only (get-challenge (challenge-id uint))
  (map-get? challenges challenge-id)
)

(define-read-only (get-player-stats (player principal))
  (default-to { wins: u0, losses: u0, total-earned: u0, total-wagered: u0 }
    (map-get? player-stats player))
)

(define-read-only (get-player-active-challenge (player principal))
  (map-get? active-challenge player)
)

(define-read-only (get-min-wager)
  (ok MIN-WAGER)
)
