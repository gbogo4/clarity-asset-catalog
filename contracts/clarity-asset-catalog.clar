;; Cryptographic Essence Cataloger
;; Provides comprehensive ownership tracking, access control, and asset lifecycle management

;; Protocol administrator designation
(define-constant PROTOCOL-OVERSEER tx-sender)

;; System response codes for operational feedback
(define-constant ERROR-ASSET-NOT-FOUND (err u301))
(define-constant ERROR-ADMIN-ONLY-OPERATION (err u307))
(define-constant ERROR-ASSET-DUPLICATE (err u302))
(define-constant ERROR-PERMISSION-DENIED (err u305))
(define-constant ERROR-RECIPIENT-INVALID (err u306))
(define-constant ERROR-ACCESS-FORBIDDEN (err u308))
(define-constant ERROR-TITLE-FORMAT-INVALID (err u303))
(define-constant ERROR-SIZE-PARAMETER-INVALID (err u304))

;; Global asset counter for unique identification
(define-data-var global-asset-counter uint u0)

;; Core asset data storage mapping
(define-map quantum-asset-vault
  { asset-identifier: uint }
  {
    title: (string-ascii 64),
    creator: principal,
    size-parameter: uint,
    creation-block: uint,
    description: (string-ascii 128),
    classification-tags: (list 10 (string-ascii 32))
  }
)

;; Access control matrix for asset permissions
(define-map access-control-matrix
  { asset-identifier: uint, authorized-user: principal }
  { viewing-enabled: bool }
)

;; Validation helper for individual classification tag
(define-private (validate-single-tag (tag (string-ascii 32)))
  (and 
    (> (len tag) u0)
    (< (len tag) u33)
  )
)

;; Comprehensive validation for classification tag collection
(define-private (validate-tag-collection (tags (list 10 (string-ascii 32))))
  (and
    (> (len tags) u0)
    (<= (len tags) u10)
    (is-eq (len (filter validate-single-tag tags)) (len tags))
  )
)

;; Asset existence verification utility
(define-private (asset-registry-contains? (asset-identifier uint))
  (is-some (map-get? quantum-asset-vault { asset-identifier: asset-identifier }))
)

;; Creator authority verification utility
(define-private (verify-creator-authority? (asset-identifier uint) (requester principal))
  (match (map-get? quantum-asset-vault { asset-identifier: asset-identifier })
    asset-data (is-eq (get creator asset-data) requester)
    false
  )
)

;; Size parameter extraction utility
(define-private (extract-size-parameter (asset-identifier uint))
  (default-to u0 
    (get size-parameter 
      (map-get? quantum-asset-vault { asset-identifier: asset-identifier })
    )
  )
)

;; String length boundary validation
(define-private (validate-string-boundaries (input (string-ascii 64)) (min-bound uint) (max-bound uint))
  (and 
    (>= (len input) min-bound)
    (<= (len input) max-bound)
  )
)

;; Counter increment with previous value return
(define-private (advance-asset-counter)
  (let ((previous-count (var-get global-asset-counter)))
    (var-set global-asset-counter (+ previous-count u1))
    (ok previous-count)
  )
)

;; Primary asset registration interface
(define-public (create-quantum-asset (title (string-ascii 64)) (size-parameter uint) (description (string-ascii 128)) (classification-tags (list 10 (string-ascii 32))))
  (let
    (
      (next-asset-id (+ (var-get global-asset-counter) u1))
    )
    ;; Comprehensive input validation sequence
    (asserts! (and (> (len title) u0) (< (len title) u65)) ERROR-TITLE-FORMAT-INVALID)
    (asserts! (and (> size-parameter u0) (< size-parameter u1000000000)) ERROR-SIZE-PARAMETER-INVALID)
    (asserts! (and (> (len description) u0) (< (len description) u129)) ERROR-TITLE-FORMAT-INVALID)
    (asserts! (validate-tag-collection classification-tags) ERROR-TITLE-FORMAT-INVALID)

    ;; Asset record creation and storage
    (map-insert quantum-asset-vault
      { asset-identifier: next-asset-id }
      {
        title: title,
        creator: tx-sender,
        size-parameter: size-parameter,
        creation-block: block-height,
        description: description,
        classification-tags: classification-tags
      }
    )

    ;; Initial access permission establishment
    (map-insert access-control-matrix
      { asset-identifier: next-asset-id, authorized-user: tx-sender }
      { viewing-enabled: true }
    )

    ;; Counter advancement and return
    (var-set global-asset-counter next-asset-id)
    (ok next-asset-id)
  )
)

;; Asset description retrieval interface
(define-public (retrieve-asset-description (asset-identifier uint))
  (let
    (
      (asset-data (unwrap! (map-get? quantum-asset-vault { asset-identifier: asset-identifier }) ERROR-ASSET-NOT-FOUND))
    )
    (ok (get description asset-data))
  )
)

;; Access permission verification interface
(define-public (check-user-access (asset-identifier uint) (user-principal principal))
  (let
    (
      (access-record (map-get? access-control-matrix { asset-identifier: asset-identifier, authorized-user: user-principal }))
    )
    (ok (is-some access-record))
  )
)

;; Classification tag count interface
(define-public (get-tag-count (asset-identifier uint))
  (let
    (
      (asset-data (unwrap! (map-get? quantum-asset-vault { asset-identifier: asset-identifier }) ERROR-ASSET-NOT-FOUND))
    )
    (ok (len (get classification-tags asset-data)))
  )
)

;; Title format validation interface
(define-public (verify-title-format (title (string-ascii 64)))
  (ok (and (> (len title) u0) (<= (len title) u64)))
)

;; Ownership transfer interface
(define-public (execute-ownership-transfer (asset-identifier uint) (recipient-principal principal))
  (let
    (
      (current-asset-data (unwrap! (map-get? quantum-asset-vault { asset-identifier: asset-identifier }) ERROR-ASSET-NOT-FOUND))
    )
    (asserts! (asset-registry-contains? asset-identifier) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get creator current-asset-data) tx-sender) ERROR-PERMISSION-DENIED)

    ;; Ownership record update execution
    (map-set quantum-asset-vault
      { asset-identifier: asset-identifier }
      (merge current-asset-data { creator: recipient-principal })
    )
    (ok true)
  )
)

;; Asset metadata modification interface
(define-public (update-asset-metadata (asset-identifier uint) (updated-title (string-ascii 64)) (updated-size-parameter uint) (updated-description (string-ascii 128)) (updated-classification-tags (list 10 (string-ascii 32))))
  (let
    (
      (existing-asset-data (unwrap! (map-get? quantum-asset-vault { asset-identifier: asset-identifier }) ERROR-ASSET-NOT-FOUND))
    )
    ;; Authorization and validation checks
    (asserts! (asset-registry-contains? asset-identifier) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get creator existing-asset-data) tx-sender) ERROR-PERMISSION-DENIED)
    (asserts! (and (> (len updated-title) u0) (< (len updated-title) u65)) ERROR-TITLE-FORMAT-INVALID)
    (asserts! (and (> updated-size-parameter u0) (< updated-size-parameter u1000000000)) ERROR-SIZE-PARAMETER-INVALID)
    (asserts! (and (> (len updated-description) u0) (< (len updated-description) u129)) ERROR-TITLE-FORMAT-INVALID)
    (asserts! (validate-tag-collection updated-classification-tags) ERROR-TITLE-FORMAT-INVALID)

    ;; Metadata update execution
    (map-set quantum-asset-vault
      { asset-identifier: asset-identifier }
      (merge existing-asset-data { 
        title: updated-title, 
        size-parameter: updated-size-parameter, 
        description: updated-description, 
        classification-tags: updated-classification-tags 
      })
    )
    (ok true)
  )
)

;; Asset removal interface
(define-public (delete-quantum-asset (asset-identifier uint))
  (let
    (
      (target-asset-data (unwrap! (map-get? quantum-asset-vault { asset-identifier: asset-identifier }) ERROR-ASSET-NOT-FOUND))
    )
    (asserts! (asset-registry-contains? asset-identifier) ERROR-ASSET-NOT-FOUND)
    (asserts! (is-eq (get creator target-asset-data) tx-sender) ERROR-PERMISSION-DENIED)

    ;; Asset record deletion execution
    (map-delete quantum-asset-vault { asset-identifier: asset-identifier })
    (ok true)
  )
)

