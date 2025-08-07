;; AssetLedger
;; Smart contract for managing real-world asset ownership records
;; Implements secure ownership tracking, transfer validation, and history logging

;; Constants
(define-constant ERR-UNAUTHORIZED (err u1))
(define-constant ERR-INVALID-PROPERTY (err u2))
(define-constant ERR-PROPERTY-EXISTS (err u3))
(define-constant ERR-NOT-HOLDER (err u4))
(define-constant ERR-INVALID-OPERATION (err u5))
(define-constant ERR-INVALID-INPUT (err u6))
(define-constant ADMIN-ADDRESS tx-sender)
(define-constant STATE-VALID "active")

;; Data Maps
(define-map properties
    { property-id: (string-utf8 36) }
    {
        holder: principal,
        details: (string-utf8 256),
        created-at: uint,
        state: (string-ascii 6)
    }
)

(define-map transfer-records
    { property-id: (string-utf8 36), record-index: uint }
    {
        from-holder: principal,
        to-holder: principal,
        timestamp: uint,
        tx-hash: (buff 32)
    }
)

(define-map property-counters
    { property-id: (string-utf8 36) }
    { latest-index: uint }
)

;; Private Functions
(define-private (validate-property-id (property-id (string-utf8 36)))
    (if (> (len property-id) u0)
        (ok property-id)
        ERR-INVALID-INPUT
    )
)

(define-private (validate-details (details (string-utf8 256)))
    (if (> (len details) u0)
        (ok details)
        ERR-INVALID-INPUT
    )
)

(define-private (check-property-exists (property-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (property-found (is-some (map-get? properties { property-id: validated-id })))
        )
        (if property-found
            (ok true)
            ERR-INVALID-PROPERTY
        )
    )
)

(define-private (verify-holder-rights (property-id (string-utf8 36)) (caller principal))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (property-info (unwrap! (map-get? properties { property-id: validated-id }) ERR-INVALID-PROPERTY))
        )
        (if (is-eq (get holder property-info) caller)
            (ok true)
            ERR-NOT-HOLDER
        )
    )
)

(define-private (log-ownership-change
    (property-id (string-utf8 36))
    (from-holder principal)
    (to-holder principal)
    (tx-hash (buff 32)))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (counter-data (default-to { latest-index: u0 }
                (map-get? property-counters { property-id: validated-id })))
            (next-index (+ (get latest-index counter-data) u1))
        )
        (begin
            (map-set transfer-records
                { property-id: validated-id, record-index: next-index }
                {
                    from-holder: from-holder,
                    to-holder: to-holder,
                    timestamp: block-height,
                    tx-hash: tx-hash
                }
            )
            (map-set property-counters
                { property-id: validated-id }
                { latest-index: next-index }
            )
            (ok next-index)
        )
    )
)

;; Public Functions
(define-public (create-property 
    (property-id (string-utf8 36))
    (details (string-utf8 256)))
    (let
        (
            (caller tx-sender)
            (validated-id (try! (validate-property-id property-id)))
            (validated-details (try! (validate-details details)))
            (property-found (is-some (map-get? properties { property-id: validated-id })))
        )
        (if property-found
            ERR-PROPERTY-EXISTS
            (begin
                (map-set properties
                    { property-id: validated-id }
                    {
                        holder: caller,
                        details: validated-details,
                        created-at: block-height,
                        state: STATE-VALID
                    }
                )
                (log-ownership-change validated-id ADMIN-ADDRESS caller (hash160 1))
            )
        )
    )
)

(define-public (change-holder
    (property-id (string-utf8 36))
    (to-holder principal))
    (let
        (
            (caller tx-sender)
            (validated-id (try! (validate-property-id property-id)))
            (rights-check (try! (verify-holder-rights validated-id caller)))
            (property-info (unwrap! (map-get? properties { property-id: validated-id }) ERR-INVALID-PROPERTY))
        )
        (begin
            (map-set properties
                { property-id: validated-id }
                (merge property-info { holder: to-holder })
            )
            (log-ownership-change 
                validated-id 
                caller 
                to-holder 
                (hash160 block-height)
            )
        )
    )
)

;; Read-only Functions
(define-read-only (get-property-holder (property-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (property-info (map-get? properties { property-id: validated-id }))
        )
        (ok (get holder (unwrap! property-info ERR-INVALID-PROPERTY)))
    )
)

(define-read-only (get-property-records (property-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (property-check (try! (check-property-exists validated-id)))
            (counter-info (unwrap! 
                (map-get? property-counters { property-id: validated-id })
                ERR-INVALID-PROPERTY))
            (latest-index (get latest-index counter-info))
        )
        (ok {
            property-id: validated-id,
            total-changes: latest-index,
            most-recent: (map-get? transfer-records 
                { property-id: validated-id, record-index: latest-index })
        })
    )
)

(define-read-only (check-property-state (property-id (string-utf8 36)))
    (let
        (
            (validated-id (try! (validate-property-id property-id)))
            (property-info (map-get? properties { property-id: validated-id }))
        )
        (if (is-some property-info)
            (ok (get state (unwrap! property-info ERR-INVALID-PROPERTY)))
            ERR-INVALID-PROPERTY
        )
    )
)