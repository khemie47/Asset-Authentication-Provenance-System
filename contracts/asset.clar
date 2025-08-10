;; Provenance Chain - Premium Asset Authentication and Provenance System

;; Error Constants
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-ASSET-NOT-REGISTERED (err u101))
(define-constant ERR-ASSET-ALREADY-LISTED (err u102))
(define-constant ERR-ASSET-NOT-AVAILABLE (err u103))
(define-constant ERR-INVALID-PRICE-POINT (err u104))
(define-constant ERR-INVALID-ASSET-ID (err u105))
(define-constant ERR-INVALID-PARAMETERS (err u106))
(define-constant ERR-INVALID-AUTHENTICITY-SCORE (err u107))

;; State Variables
(define-data-var registry-authority principal tx-sender)
(define-data-var asset-sequence-counter uint u0)

;; Authorized Authentication Specialists Map
(define-map AuthenticationSpecialists
    principal 
    bool
)

;; Validation Helper Functions
(define-private (is-valid-asset-identifier (id uint))
    (and 
        (> id u0)
        (<= id (var-get asset-sequence-counter))
    )
)

(define-private (is-valid-description (desc (string-utf8 256)))
    (and 
        (> (len desc) u0)
        (< (len desc) u256)
    )
)

(define-private (is-valid-custody-location (location (string-utf8 100)))
    (and 
        (> (len location) u0)
        (< (len location) u100)
    )
)

(define-private (is-valid-authenticity-rating (rating uint))
    (and 
        (>= rating u0)
        (<= rating u100)
    )
)

(define-private (is-valid-participant (address principal))
    (and
        (not (is-eq address (var-get registry-authority)))
        (not (is-eq address 'SP000000000000000000002Q6VF78)))
)

;; Core Data Structures
(define-map AssetProvenanceRegistry
    { asset-id: uint }
    {
        custodian: principal,
        asset-description: (string-utf8 256),
        custody-location: (string-utf8 100),
        authenticity-score: uint,
        marketplace-status: bool
    }
)

(define-map AssetMarketplace
    { asset-id: uint }
    {
        asking-price: uint,
        listing-owner: principal
    }
)

;; Administrative Functions
(define-public (transfer-registry-authority (new-authority principal))
    (begin
        (asserts! (is-eq tx-sender (var-get registry-authority)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (is-eq new-authority tx-sender)) ERR-INVALID-PARAMETERS)
        (ok (var-set registry-authority new-authority))
    )
)

(define-public (manage-authentication-specialist (specialist principal) (authorization bool))
    (begin
        (asserts! (is-eq tx-sender (var-get registry-authority)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-valid-participant specialist) ERR-INVALID-PARAMETERS)
        (ok (map-set AuthenticationSpecialists specialist authorization))
    )
)

;; Asset Registration and Management Functions
(define-public (register-premium-asset
    (asset-description (string-utf8 256))
    (custody-location (string-utf8 100))
    )
    (begin
        (asserts! (is-valid-description asset-description) ERR-INVALID-PARAMETERS)
        (asserts! (is-valid-custody-location custody-location) ERR-INVALID-PARAMETERS)
        (let
            (
                (next-asset-id (+ (var-get asset-sequence-counter) u1))
            )
            (map-set AssetProvenanceRegistry
                { asset-id: next-asset-id }
                {
                    custodian: tx-sender,
                    asset-description: asset-description,
                    custody-location: custody-location,
                    authenticity-score: u100,
                    marketplace-status: false
                }
            )
            (var-set asset-sequence-counter next-asset-id)
            (ok next-asset-id)
        )
    )
)

(define-public (update-custody-location
    (asset-id uint)
    (new-custody-location (string-utf8 100))
    )
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (asserts! (is-valid-custody-location new-custody-location) ERR-INVALID-PARAMETERS)
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
            )
            (asserts! (is-eq tx-sender (get custodian asset-record)) ERR-UNAUTHORIZED-ACCESS)
            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record { custody-location: new-custody-location })
            )
            (ok true)
        )
    )
)

(define-public (update-authenticity-assessment
    (asset-id uint)
    (new-authenticity-score uint)
    )
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (asserts! (is-valid-authenticity-rating new-authenticity-score) ERR-INVALID-AUTHENTICITY-SCORE)
        (asserts! (default-to false (map-get? AuthenticationSpecialists tx-sender)) ERR-UNAUTHORIZED-ACCESS)
        
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
            )
            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record { authenticity-score: new-authenticity-score })
            )
            (ok true)
        )
    )
)

(define-public (transfer-asset-custody
    (asset-id uint)
    (new-custodian principal)
    )
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (asserts! (not (is-eq new-custodian tx-sender)) ERR-INVALID-PARAMETERS)
        (asserts! (is-valid-participant new-custodian) ERR-INVALID-PARAMETERS)
        
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
            )
            ;; Verify custody ownership and marketplace availability
            (asserts! (is-eq (get custodian asset-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
            (asserts! (not (get marketplace-status asset-record)) ERR-ASSET-ALREADY-LISTED)
            
            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record { custodian: new-custodian })
            )
            (ok true)
        )
    )
)

;; Marketplace Functions
(define-public (list-asset-for-sale
    (asset-id uint)
    (asking-price uint)
    )
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (asserts! (> asking-price u0) ERR-INVALID-PRICE-POINT)
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
            )
            (asserts! (is-eq (get custodian asset-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
            (asserts! (not (get marketplace-status asset-record)) ERR-ASSET-ALREADY-LISTED)

            (map-set AssetMarketplace
                { asset-id: asset-id }
                {
                    asking-price: asking-price,
                    listing-owner: tx-sender
                }
            )

            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record { marketplace-status: true })
            )
            (ok true)
        )
    )
)

(define-public (remove-asset-listing (asset-id uint))
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
                (marketplace-listing (unwrap! (map-get? AssetMarketplace { asset-id: asset-id }) ERR-ASSET-NOT-AVAILABLE))
            )
            (asserts! (is-eq tx-sender (get listing-owner marketplace-listing)) ERR-UNAUTHORIZED-ACCESS)

            (map-delete AssetMarketplace { asset-id: asset-id })
            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record { marketplace-status: false })
            )
            (ok true)
        )
    )
)

(define-public (acquire-listed-asset (asset-id uint))
    (begin
        (asserts! (is-valid-asset-identifier asset-id) ERR-INVALID-ASSET-ID)
        (let
            (
                (asset-record (unwrap! (map-get? AssetProvenanceRegistry { asset-id: asset-id }) ERR-ASSET-NOT-REGISTERED))
                (marketplace-listing (unwrap! (map-get? AssetMarketplace { asset-id: asset-id }) ERR-ASSET-NOT-AVAILABLE))
            )
            (asserts! (not (is-eq tx-sender (get listing-owner marketplace-listing))) ERR-UNAUTHORIZED-ACCESS)

            (map-delete AssetMarketplace { asset-id: asset-id })
            (map-set AssetProvenanceRegistry
                { asset-id: asset-id }
                (merge asset-record {
                    custodian: tx-sender,
                    marketplace-status: false
                })
            )
            (ok true)
        )
    )
)

;; Query Functions
(define-read-only (get-asset-provenance-record (asset-id uint))
    (if (is-valid-asset-identifier asset-id)
        (map-get? AssetProvenanceRegistry { asset-id: asset-id })
        none
    )
)

(define-read-only (get-marketplace-listing (asset-id uint))
    (if (is-valid-asset-identifier asset-id)
        (map-get? AssetMarketplace { asset-id: asset-id })
        none
    )
)

(define-read-only (get-registry-authority)
    (var-get registry-authority)
)

(define-read-only (is-authorized-specialist (address principal))
    (default-to false (map-get? AuthenticationSpecialists address))
)