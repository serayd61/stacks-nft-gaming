;; title: loot-box
;; version: 1.0.0
;; summary: Loot box purchase and opening with rarity tiers
;; description: Buy loot boxes at different price tiers. Random loot generation
;;   using block-height. Rarities: common 60%, rare 25%, epic 10%, legendary 5%.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-FOUND (err u301))
(define-constant ERR-INVALID-TIER (err u302))
(define-constant ERR-NOT-OWNER (err u303))
(define-constant ERR-ALREADY-OPENED (err u304))

;; Price tiers in microSTX
(define-constant TIER-BRONZE u2000000)   ;; 2 STX
(define-constant TIER-SILVER u5000000)   ;; 5 STX
(define-constant TIER-GOLD u10000000)    ;; 10 STX
(define-constant TIER-DIAMOND u25000000) ;; 25 STX

;; Rarity thresholds (out of 100)
;; common: 0-59 (60%), rare: 60-84 (25%), epic: 85-94 (10%), legendary: 95-99 (5%)
(define-constant RARE-THRESHOLD u60)
(define-constant EPIC-THRESHOLD u85)
(define-constant LEGENDARY-THRESHOLD u95)

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var box-nonce uint u0)
(define-data-var total-boxes-sold uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

;; tier: 1=bronze, 2=silver, 3=gold, 4=diamond
;; opened: has the box been opened
(define-map loot-boxes uint {
  owner: principal,
  tier: uint,
  opened: bool,
  purchased-at: uint
})

;; rarity: 1=common, 2=rare, 3=epic, 4=legendary
(define-map loot-results uint {
  rarity: uint,
  bonus-strength: uint,
  bonus-defense: uint,
  bonus-speed: uint,
  bonus-luck: uint,
  stx-reward: uint
})

;; ============================================================
;; Public Functions
;; ============================================================

(define-public (buy-loot-box (tier uint))
  (let
    (
      (box-id (+ (var-get box-nonce) u1))
      (price (unwrap! (get-tier-price tier) ERR-INVALID-TIER))
    )
    (try! (stx-transfer? price tx-sender CONTRACT-OWNER))
    (map-set loot-boxes box-id {
      owner: tx-sender,
      tier: tier,
      opened: false,
      purchased-at: block-height
    })
    (var-set box-nonce box-id)
    (var-set total-boxes-sold (+ (var-get total-boxes-sold) u1))
    (ok box-id)
  )
)

(define-public (open-loot-box (box-id uint))
  (let
    (
      (box (unwrap! (map-get? loot-boxes box-id) ERR-NOT-FOUND))
      (tier (get tier box))
      (seed (+ block-height box-id))
      (rarity-roll (mod seed u100))
      (rarity (determine-rarity rarity-roll))
      (multiplier (get-tier-multiplier tier))
      (rarity-mult (get-rarity-multiplier rarity))
      (base-bonus (+ u1 (mod seed u5)))
      (bonus (* (* base-bonus multiplier) rarity-mult))
      (stx-reward (calculate-stx-reward rarity tier))
    )
    (asserts! (is-eq tx-sender (get owner box)) ERR-NOT-OWNER)
    (asserts! (not (get opened box)) ERR-ALREADY-OPENED)
    (map-set loot-boxes box-id (merge box { opened: true }))
    (map-set loot-results box-id {
      rarity: rarity,
      bonus-strength: (+ bonus (mod (+ seed u3) u3)),
      bonus-defense: (+ bonus (mod (+ seed u7) u3)),
      bonus-speed: (+ bonus (mod (+ seed u13) u3)),
      bonus-luck: (+ bonus (mod (+ seed u19) u3)),
      stx-reward: stx-reward
    })
    (if (> stx-reward u0)
      (try! (as-contract (stx-transfer? stx-reward tx-sender (get owner box))))
      true
    )
    (ok {
      rarity: rarity,
      box-id: box-id
    })
  )
)

;; ============================================================
;; Private Functions
;; ============================================================

(define-private (determine-rarity (roll uint))
  (if (>= roll LEGENDARY-THRESHOLD)
    u4 ;; legendary
    (if (>= roll EPIC-THRESHOLD)
      u3 ;; epic
      (if (>= roll RARE-THRESHOLD)
        u2 ;; rare
        u1 ;; common
      )
    )
  )
)

(define-private (get-tier-multiplier (tier uint))
  (if (is-eq tier u4) u4
    (if (is-eq tier u3) u3
      (if (is-eq tier u2) u2
        u1)))
)

(define-private (get-rarity-multiplier (rarity uint))
  (if (is-eq rarity u4) u5
    (if (is-eq rarity u3) u3
      (if (is-eq rarity u2) u2
        u1)))
)

(define-private (calculate-stx-reward (rarity uint) (tier uint))
  (let
    (
      (base (get-tier-multiplier tier))
    )
    (if (is-eq rarity u4) (* base u5000000)  ;; legendary: 5x tier STX
      (if (is-eq rarity u3) (* base u2000000) ;; epic: 2x tier STX
        (if (is-eq rarity u2) (* base u500000) ;; rare: 0.5x tier STX
          u0))) ;; common: no STX reward
  )
)

;; ============================================================
;; Read Only Functions
;; ============================================================

(define-read-only (get-loot-box (box-id uint))
  (map-get? loot-boxes box-id)
)

(define-read-only (get-loot-result (box-id uint))
  (map-get? loot-results box-id)
)

(define-read-only (get-tier-price (tier uint))
  (if (is-eq tier u1) (some TIER-BRONZE)
    (if (is-eq tier u2) (some TIER-SILVER)
      (if (is-eq tier u3) (some TIER-GOLD)
        (if (is-eq tier u4) (some TIER-DIAMOND)
          none))))
)

(define-read-only (get-total-boxes-sold)
  (ok (var-get total-boxes-sold))
)

(define-read-only (get-rarity-name (rarity uint))
  (if (is-eq rarity u4) (ok "legendary")
    (if (is-eq rarity u3) (ok "epic")
      (if (is-eq rarity u2) (ok "rare")
        (if (is-eq rarity u1) (ok "common")
          (err u0)))))
)
