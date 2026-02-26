;; title: game-nft
;; version: 1.0.0
;; summary: SIP-009 compliant gaming NFT with character attributes and leveling
;; description: Mint characters with strength, defense, speed, luck attributes.
;;   Level up system and attribute upgrades for on-chain gaming.

;; ============================================================
;; Traits
;; ============================================================

(define-trait nft-trait
  (
    (get-last-token-id () (response uint uint))
    (get-token-uri (uint) (response (optional (string-ascii 256)) uint))
    (get-owner (uint) (response (optional principal) uint))
    (transfer (uint principal principal) (response bool uint))
  )
)

;; ============================================================
;; Token Definition
;; ============================================================

(define-non-fungible-token game-character uint)

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-NOT-OWNER (err u103))
(define-constant ERR-MAX-LEVEL (err u104))
(define-constant ERR-INSUFFICIENT-POINTS (err u105))
(define-constant ERR-INVALID-ATTRIBUTE (err u106))

(define-constant MAX-LEVEL u50)
(define-constant MINT-PRICE u5000000) ;; 5 STX
(define-constant LEVEL-UP-PRICE u1000000) ;; 1 STX per level

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var last-token-id uint u0)
(define-data-var base-uri (string-ascii 256) "https://stacks-nft-gaming.io/metadata/")

;; ============================================================
;; Data Maps
;; ============================================================

(define-map character-attributes uint {
  strength: uint,
  defense: uint,
  speed: uint,
  luck: uint,
  level: uint,
  experience: uint,
  upgrade-points: uint
})

(define-map character-names uint (string-ascii 32))

;; ============================================================
;; SIP-009 Functions
;; ============================================================

(define-read-only (get-last-token-id)
  (ok (var-get last-token-id))
)

(define-read-only (get-token-uri (token-id uint))
  (ok (some (var-get base-uri)))
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? game-character token-id))
)

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) ERR-NOT-AUTHORIZED)
    (nft-transfer? game-character token-id sender recipient)
  )
)

;; ============================================================
;; Mint Function
;; ============================================================

(define-public (mint-character (name (string-ascii 32)))
  (let
    (
      (new-id (+ (var-get last-token-id) u1))
      (seed (mod block-height u100))
      (base-str (+ u5 (mod seed u6)))
      (base-def (+ u5 (mod (+ seed u17) u6)))
      (base-spd (+ u5 (mod (+ seed u31) u6)))
      (base-lck (+ u5 (mod (+ seed u47) u6)))
    )
    (try! (stx-transfer? MINT-PRICE tx-sender CONTRACT-OWNER))
    (try! (nft-mint? game-character new-id tx-sender))
    (map-set character-attributes new-id {
      strength: base-str,
      defense: base-def,
      speed: base-spd,
      luck: base-lck,
      level: u1,
      experience: u0,
      upgrade-points: u0
    })
    (map-set character-names new-id name)
    (var-set last-token-id new-id)
    (ok new-id)
  )
)

;; ============================================================
;; Level Up and Upgrade Functions
;; ============================================================

(define-public (level-up (token-id uint))
  (let
    (
      (owner (unwrap! (nft-get-owner? game-character token-id) ERR-NOT-FOUND))
      (attrs (unwrap! (map-get? character-attributes token-id) ERR-NOT-FOUND))
      (current-level (get level attrs))
      (new-level (+ current-level u1))
    )
    (asserts! (is-eq tx-sender owner) ERR-NOT-OWNER)
    (asserts! (< current-level MAX-LEVEL) ERR-MAX-LEVEL)
    (try! (stx-transfer? (* LEVEL-UP-PRICE new-level) tx-sender CONTRACT-OWNER))
    (map-set character-attributes token-id (merge attrs {
      level: new-level,
      upgrade-points: (+ (get upgrade-points attrs) u3)
    }))
    (ok new-level)
  )
)

(define-public (upgrade-attribute (token-id uint) (attribute (string-ascii 10)) (points uint))
  (let
    (
      (owner (unwrap! (nft-get-owner? game-character token-id) ERR-NOT-FOUND))
      (attrs (unwrap! (map-get? character-attributes token-id) ERR-NOT-FOUND))
      (available (get upgrade-points attrs))
    )
    (asserts! (is-eq tx-sender owner) ERR-NOT-OWNER)
    (asserts! (>= available points) ERR-INSUFFICIENT-POINTS)
    (if (is-eq attribute "strength")
      (ok (map-set character-attributes token-id (merge attrs {
        strength: (+ (get strength attrs) points),
        upgrade-points: (- available points)
      })))
      (if (is-eq attribute "defense")
        (ok (map-set character-attributes token-id (merge attrs {
          defense: (+ (get defense attrs) points),
          upgrade-points: (- available points)
        })))
        (if (is-eq attribute "speed")
          (ok (map-set character-attributes token-id (merge attrs {
            speed: (+ (get speed attrs) points),
            upgrade-points: (- available points)
          })))
          (if (is-eq attribute "luck")
            (ok (map-set character-attributes token-id (merge attrs {
              luck: (+ (get luck attrs) points),
              upgrade-points: (- available points)
            })))
            ERR-INVALID-ATTRIBUTE
          )
        )
      )
    )
  )
)

;; ============================================================
;; Add Experience (callable by other contracts)
;; ============================================================

(define-public (add-experience (token-id uint) (exp uint))
  (let
    (
      (attrs (unwrap! (map-get? character-attributes token-id) ERR-NOT-FOUND))
    )
    (ok (map-set character-attributes token-id (merge attrs {
      experience: (+ (get experience attrs) exp)
    })))
  )
)

;; ============================================================
;; Read Only Functions
;; ============================================================

(define-read-only (get-character-attributes (token-id uint))
  (map-get? character-attributes token-id)
)

(define-read-only (get-character-name (token-id uint))
  (map-get? character-names token-id)
)

(define-read-only (get-total-power (token-id uint))
  (match (map-get? character-attributes token-id)
    attrs (ok (+ (get strength attrs) (get defense attrs) (get speed attrs) (get luck attrs)))
    ERR-NOT-FOUND
  )
)

(define-read-only (get-mint-price)
  (ok MINT-PRICE)
)
