;; Title: Opus Trust
;; Description: A decentralized freelance escrow with an "AWOL Client" protection mechanism.
;; Author: Gemini
;; Version: 1.0.0

;; --------------------------------------------------------------------------
;; Constants & Error Codes
;; --------------------------------------------------------------------------

(define-constant CONTRACT-OWNER tx-sender)

;; Error Codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-GIG-NOT-FOUND (err u101))
(define-constant ERR-WRONG-STATE (err u102))
(define-constant ERR-DEADLINE-NOT-MET (err u103))
(define-constant ERR-INSUFFICIENT-FUNDS (err u104))
(define-constant ERR-SAME-PARTIES (err u105))
(define-constant ERR-REVIEW-PERIOD-ACTIVE (err u106))

;; Gig States
(define-constant STATE-CREATED u1)
(define-constant STATE-SUBMITTED u2)
(define-constant STATE-COMPLETED u3)
(define-constant STATE-CANCELLED u4)
(define-constant STATE-DISPUTED u5)

;; Configuration
;; 144 blocks is approx 24 hours on Bitcoin/Stacks
(define-constant AWOL-WINDOW u720) ;; Approx 5 days to review work before auto-release

;; --------------------------------------------------------------------------
;; Data Variables
;; --------------------------------------------------------------------------

(define-data-var gig-nonce uint u0)

;; --------------------------------------------------------------------------
;; Data Maps
;; --------------------------------------------------------------------------

(define-map Gigs
    uint ;; gig-id
    {
        buyer: principal,
        seller: principal,
        amount: uint,
        state: uint,
        deadline: uint,
        created-at: uint,
        submitted-at: uint
    }
)

;; --------------------------------------------------------------------------
;; Read-Only Functions
;; --------------------------------------------------------------------------

(define-read-only (get-gig (gig-id uint))
    (map-get? Gigs gig-id)
)

(define-read-only (get-gig-state (gig-id uint))
    (match (map-get? Gigs gig-id)
        gig (ok (get state gig))
        (err ERR-GIG-NOT-FOUND)
    )
)

;; --------------------------------------------------------------------------
;; Core Functions
;; --------------------------------------------------------------------------

;; 1. Create a Gig
;; The Buyer locks funds into the contract, setting a Seller and a Deadline.
(define-public (create-gig (seller principal) (amount uint) (duration-blocks uint))
    (let
        (
            (gig-id (+ (var-get gig-nonce) u1))
            (buyer tx-sender)
        )
        ;; Assertions
        (asserts! (> amount u0) ERR-INSUFFICIENT-FUNDS)
        (asserts! (not (is-eq buyer seller)) ERR-SAME-PARTIES)

        ;; Transfer STX from Buyer to Vault
        (try! (stx-transfer? amount buyer (as-contract tx-sender)))

        ;; Create Gig Record
        (map-insert Gigs gig-id {
            buyer: buyer,
            seller: seller,
            amount: amount,
            state: STATE-CREATED,
            deadline: (+ stacks-block-height duration-blocks),
            created-at: stacks-block-height,
            submitted-at: u0
        })

        ;; Increment Nonce
        (var-set gig-nonce gig-id)
        (ok gig-id)
    )
)

;; 2. Submit Work
;; The Seller marks the work as done. This starts the timer for the "AWOL" clause.
(define-public (submit-work (gig-id uint))
    (let
        (
            (gig (unwrap! (map-get? Gigs gig-id) ERR-GIG-NOT-FOUND))
        )
        ;; Only Seller can submit
        (asserts! (is-eq tx-sender (get seller gig)) ERR-NOT-AUTHORIZED)
        ;; Must be in CREATED state
        (asserts! (is-eq (get state gig) STATE-CREATED) ERR-WRONG-STATE)

        ;; Update State
        (ok (map-set Gigs gig-id (merge gig {
            state: STATE-SUBMITTED,
            submitted-at: stacks-block-height
        })))
    )
)

;; 3. Approve Work (Happy Path)
;; The Buyer approves the work, releasing funds to the Seller.
(define-public (approve-work (gig-id uint))
    (let
        (
            (gig (unwrap! (map-get? Gigs gig-id) ERR-GIG-NOT-FOUND))
        )
        ;; Only Buyer can approve
        (asserts! (is-eq tx-sender (get buyer gig)) ERR-NOT-AUTHORIZED)
        ;; Must be SUBMITTED
        (asserts! (is-eq (get state gig) STATE-SUBMITTED) ERR-WRONG-STATE)

        ;; Transfer Funds to Seller
        (try! (as-contract (stx-transfer? (get amount gig) tx-sender (get seller gig))))

        ;; Close Gig
        (ok (map-set Gigs gig-id (merge gig { state: STATE-COMPLETED })))
    )
)

;; 4. Cancel Gig (Refund)
;; Buyer can cancel only if work hasn't been submitted yet.
(define-public (cancel-gig (gig-id uint))
    (let
        (
            (gig (unwrap! (map-get? Gigs gig-id) ERR-GIG-NOT-FOUND))
        )
        ;; Only Buyer can cancel
        (asserts! (is-eq tx-sender (get buyer gig)) ERR-NOT-AUTHORIZED)
        ;; Must be CREATED (Seller hasn't started/submitted yet)
        (asserts! (is-eq (get state gig) STATE-CREATED) ERR-WRONG-STATE)

        ;; Refund Buyer
        (try! (as-contract (stx-transfer? (get amount gig) tx-sender (get buyer gig))))

        ;; Mark Cancelled
        (ok (map-set Gigs gig-id (merge gig { state: STATE-CANCELLED })))
    )
)

;; 5. Claim Abandoned (The Innovation)
;; If the Seller submitted work, and the Buyer has gone silent for > AWOL-WINDOW (5 days),
;; the Seller can force-claim the funds.
(define-public (claim-abandoned (gig-id uint))
    (let
        (
            (gig (unwrap! (map-get? Gigs gig-id) ERR-GIG-NOT-FOUND))
            (blocks-passed (- stacks-block-height (get submitted-at gig)))
        )
        ;; Only Seller can claim
        (asserts! (is-eq tx-sender (get seller gig)) ERR-NOT-AUTHORIZED)
        ;; Must be SUBMITTED state
        (asserts! (is-eq (get state gig) STATE-SUBMITTED) ERR-WRONG-STATE)
        ;; Must have waited long enough
        (asserts! (> blocks-passed AWOL-WINDOW) ERR-REVIEW-PERIOD-ACTIVE)

        ;; Transfer Funds to Seller (Auto-release)
        (try! (as-contract (stx-transfer? (get amount gig) tx-sender (get seller gig))))

        ;; Close Gig
        (ok (map-set Gigs gig-id (merge gig { state: STATE-COMPLETED })))
    )
)

;; --------------------------------------------------------------------------
;; Admin / Utility Functions
;; --------------------------------------------------------------------------

;; Allow contract owner to arbitrate only in disputed states (Future implementation hook)
;; For now, this is a clean, automated escrow.

(print "Opus Trust Contract Initialized")