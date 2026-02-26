;; title: marketplace-gaming
;; version: 1.0.0
;; summary: Gaming-specific NFT marketplace for game items
;; description: List, buy, and trade game items. Equipment sets and bundle sales.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-NOT-FOUND (err u401))
(define-constant ERR-ALREADY-LISTED (err u402))
(define-constant ERR-NOT-LISTED (err u403))
(define-constant ERR-PRICE-ZERO (err u404))
(define-constant ERR-CANNOT-BUY-OWN (err u405))
(define-constant ERR-LISTING-EXPIRED (err u406))
(define-constant PLATFORM-FEE u3) ;; 3% fee
(define-constant LISTING-DURATION u4320) ;; ~30 days in blocks

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var listing-nonce uint u0)
(define-data-var total-volume uint u0)

;; ============================================================
;; Data Maps
;; ============================================================

(define-map listings uint {
  seller: principal,
  nft-id: uint,
  price: uint,
  listed-at: uint,
  active: bool,
  category: (string-ascii 20)
})

(define-map nft-to-listing uint uint)

(define-map trade-offers uint {
  offerer: principal,
  offer-nft: uint,
  wanted-nft: uint,
  stx-addition: uint,
  active: bool
})

(define-data-var trade-nonce uint u0)

;; ============================================================
;; Listing Functions
;; ============================================================

(define-public (list-item (nft-id uint) (price uint) (category (string-ascii 20)))
  (let
    (
      (id (+ (var-get listing-nonce) u1))
    )
    (asserts! (> price u0) ERR-PRICE-ZERO)
    (asserts! (is-none (map-get? nft-to-listing nft-id)) ERR-ALREADY-LISTED)
    (try! (contract-call? .game-nft transfer nft-id tx-sender (as-contract tx-sender)))
    (map-set listings id {
      seller: tx-sender,
      nft-id: nft-id,
      price: price,
      listed-at: block-height,
      active: true,
      category: category
    })
    (map-set nft-to-listing nft-id id)
    (var-set listing-nonce id)
    (ok id)
  )
)

(define-public (buy-item (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) ERR-NOT-FOUND))
      (price (get price listing))
      (seller (get seller listing))
      (nft-id (get nft-id listing))
      (fee (/ (* price PLATFORM-FEE) u100))
      (payment (- price fee))
    )
    (asserts! (get active listing) ERR-NOT-LISTED)
    (asserts! (not (is-eq tx-sender seller)) ERR-CANNOT-BUY-OWN)
    (asserts! (<= (- block-height (get listed-at listing)) LISTING-DURATION) ERR-LISTING-EXPIRED)
    (try! (stx-transfer? price tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? payment tx-sender seller)))
    (try! (as-contract (stx-transfer? fee tx-sender CONTRACT-OWNER)))
    (try! (as-contract (contract-call? .game-nft transfer nft-id tx-sender tx-sender)))
    (map-set listings listing-id (merge listing { active: false }))
    (map-delete nft-to-listing nft-id)
    (var-set total-volume (+ (var-get total-volume) price))
    (ok true)
  )
)

(define-public (cancel-listing (listing-id uint))
  (let
    (
      (listing (unwrap! (map-get? listings listing-id) ERR-NOT-FOUND))
      (nft-id (get nft-id listing))
    )
    (asserts! (is-eq tx-sender (get seller listing)) ERR-NOT-AUTHORIZED)
    (asserts! (get active listing) ERR-NOT-LISTED)
    (try! (as-contract (contract-call? .game-nft transfer nft-id tx-sender (get seller listing))))
    (map-set listings listing-id (merge listing { active: false }))
    (map-delete nft-to-listing nft-id)
    (ok true)
  )
)

;; ============================================================
;; Trade Functions
;; ============================================================

(define-public (create-trade-offer (offer-nft uint) (wanted-nft uint) (stx-addition uint))
  (let
    (
      (id (+ (var-get trade-nonce) u1))
    )
    (try! (contract-call? .game-nft transfer offer-nft tx-sender (as-contract tx-sender)))
    (if (> stx-addition u0)
      (try! (stx-transfer? stx-addition tx-sender (as-contract tx-sender)))
      true
    )
    (map-set trade-offers id {
      offerer: tx-sender,
      offer-nft: offer-nft,
      wanted-nft: wanted-nft,
      stx-addition: stx-addition,
      active: true
    })
    (var-set trade-nonce id)
    (ok id)
  )
)

(define-public (accept-trade (trade-id uint))
  (let
    (
      (trade (unwrap! (map-get? trade-offers trade-id) ERR-NOT-FOUND))
      (offerer (get offerer trade))
    )
    (asserts! (get active trade) ERR-NOT-LISTED)
    (try! (contract-call? .game-nft transfer (get wanted-nft trade) tx-sender offerer))
    (try! (as-contract (contract-call? .game-nft transfer (get offer-nft trade) tx-sender tx-sender)))
    (if (> (get stx-addition trade) u0)
      (try! (as-contract (stx-transfer? (get stx-addition trade) tx-sender tx-sender)))
      true
    )
    (map-set trade-offers trade-id (merge trade { active: false }))
    (ok true)
  )
)

;; ============================================================
;; Read Only Functions
;; ============================================================

(define-read-only (get-listing (listing-id uint))
  (map-get? listings listing-id)
)

(define-read-only (get-nft-listing-id (nft-id uint))
  (map-get? nft-to-listing nft-id)
)

(define-read-only (get-trade-offer (trade-id uint))
  (map-get? trade-offers trade-id)
)

(define-read-only (get-total-volume)
  (ok (var-get total-volume))
)
