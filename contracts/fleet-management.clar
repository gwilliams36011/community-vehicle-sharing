;; Fleet Management Contract
;; Manage shared vehicle fleet including maintenance and availability

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-data (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-vehicle-unavailable (err u105))
(define-constant err-maintenance-required (err u106))

;; Data variables
(define-data-var total-vehicles uint u0)
(define-data-var registration-fee uint u5000000) ;; 5 STX in microSTX
(define-data-var maintenance-reserve uint u0) ;; Pool for maintenance costs

;; Data maps
(define-map vehicles
  { vehicle-id: uint }
  {
    owner: principal,
    make: (string-ascii 50),
    model: (string-ascii 50),
    year: uint,
    license-plate: (string-ascii 20),
    vin: (string-ascii 50),
    status: (string-ascii 20), ;; "available", "in-use", "maintenance", "retired"
    mileage: uint,
    fuel-type: (string-ascii 20),
    seating-capacity: uint,
    registration-date: uint,
    last-maintenance: uint,
    next-maintenance: uint,
    total-trips: uint,
    maintenance-cost: uint
  }
)

(define-map vehicle-maintenance
  { vehicle-id: uint, maintenance-id: uint }
  {
    maintenance-type: (string-ascii 100),
    cost: uint,
    description: (string-ascii 500),
    performed-by: (string-ascii 100),
    date-performed: uint,
    mileage-at-service: uint
  }
)

(define-map vehicle-insurance
  { vehicle-id: uint }
  {
    policy-number: (string-ascii 50),
    provider: (string-ascii 100),
    premium-annual: uint,
    coverage-start: uint,
    coverage-end: uint,
    deductible: uint
  }
)

(define-map vehicle-availability
  { vehicle-id: uint }
  {
    available: bool,
    current-user: (optional principal),
    reserved-until: (optional uint),
    location: (string-ascii 200),
    fuel-level: uint, ;; percentage 0-100
    last-updated: uint
  }
)

(define-map owner-vehicles
  { owner: principal }
  { vehicle-count: uint, total-contribution: uint }
)

;; Public functions

;; Register vehicle in fleet
(define-public (register-vehicle 
    (make (string-ascii 50))
    (model (string-ascii 50))
    (year uint)
    (license-plate (string-ascii 20))
    (vin (string-ascii 50))
    (fuel-type (string-ascii 20))
    (seating-capacity uint)
    (current-mileage uint)
  )
  (let 
    (
      (vehicle-id (+ (var-get total-vehicles) u1))
      (owner-info (default-to
        { vehicle-count: u0, total-contribution: u0 }
        (map-get? owner-vehicles { owner: tx-sender })
      ))
    )
    
    (asserts! (> (len make) u0) err-invalid-data)
    (asserts! (> (len model) u0) err-invalid-data)
    (asserts! (> year u1900) err-invalid-data)
    (asserts! (> (len license-plate) u0) err-invalid-data)
    (asserts! (> seating-capacity u0) err-invalid-data)
    
    ;; Pay registration fee
    (try! (stx-transfer? (var-get registration-fee) tx-sender contract-owner))
    
    ;; Register vehicle
    (map-set vehicles
      { vehicle-id: vehicle-id }
      {
        owner: tx-sender,
        make: make,
        model: model,
        year: year,
        license-plate: license-plate,
        vin: vin,
        status: "available",
        mileage: current-mileage,
        fuel-type: fuel-type,
        seating-capacity: seating-capacity,
        registration-date: block-height,
        last-maintenance: block-height,
        next-maintenance: (+ block-height u5000), ;; ~5000 blocks for next maintenance
        total-trips: u0,
        maintenance-cost: u0
      }
    )
    
    ;; Initialize availability
    (map-set vehicle-availability
      { vehicle-id: vehicle-id }
      {
        available: true,
        current-user: none,
        reserved-until: none,
        location: "Community Hub",
        fuel-level: u100,
        last-updated: block-height
      }
    )
    
    ;; Update owner information
    (map-set owner-vehicles
      { owner: tx-sender }
      {
        vehicle-count: (+ (get vehicle-count owner-info) u1),
        total-contribution: (+ (get total-contribution owner-info) (var-get registration-fee))
      }
    )
    
    (var-set total-vehicles vehicle-id)
    (ok vehicle-id)
  )
)

;; Schedule maintenance
(define-public (schedule-maintenance 
    (vehicle-id uint)
    (maintenance-type (string-ascii 100))
    (estimated-cost uint)
    (description (string-ascii 500))
  )
  (let 
    (
      (vehicle-info (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
      (maintenance-id (+ (get total-trips vehicle-info) u1))
    )
    
    (asserts! (or 
                (is-eq tx-sender (get owner vehicle-info))
                (is-eq tx-sender contract-owner)
              ) err-unauthorized)
    
    ;; Update vehicle status to maintenance
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-info {
        status: "maintenance",
        next-maintenance: (+ block-height u5000)
      })
    )
    
    ;; Update availability
    (map-set vehicle-availability
      { vehicle-id: vehicle-id }
      {
        available: false,
        current-user: none,
        reserved-until: none,
        location: "Maintenance Shop",
        fuel-level: u0,
        last-updated: block-height
      }
    )
    
    ;; Add to maintenance reserve
    (var-set maintenance-reserve (+ (var-get maintenance-reserve) estimated-cost))
    
    (ok maintenance-id)
  )
)

;; Complete maintenance
(define-public (complete-maintenance 
    (vehicle-id uint)
    (maintenance-id uint)
    (actual-cost uint)
    (performed-by (string-ascii 100))
    (description (string-ascii 500))
  )
  (let 
    (
      (vehicle-info (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
    )
    
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status vehicle-info) "maintenance") err-invalid-data)
    
    ;; Record maintenance
    (map-set vehicle-maintenance
      { vehicle-id: vehicle-id, maintenance-id: maintenance-id }
      {
        maintenance-type: "scheduled",
        cost: actual-cost,
        description: description,
        performed-by: performed-by,
        date-performed: block-height,
        mileage-at-service: (get mileage vehicle-info)
      }
    )
    
    ;; Update vehicle
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-info {
        status: "available",
        last-maintenance: block-height,
        next-maintenance: (+ block-height u5000),
        maintenance-cost: (+ (get maintenance-cost vehicle-info) actual-cost)
      })
    )
    
    ;; Update availability
    (map-set vehicle-availability
      { vehicle-id: vehicle-id }
      {
        available: true,
        current-user: none,
        reserved-until: none,
        location: "Community Hub",
        fuel-level: u100,
        last-updated: block-height
      }
    )
    
    ;; Update maintenance reserve
    (var-set maintenance-reserve (- (var-get maintenance-reserve) actual-cost))
    
    (ok actual-cost)
  )
)

;; Update vehicle status
(define-public (update-vehicle-status (vehicle-id uint) (new-status (string-ascii 20)))
  (let 
    (
      (vehicle-info (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
    )
    
    (asserts! (or 
                (is-eq tx-sender (get owner vehicle-info))
                (is-eq tx-sender contract-owner)
              ) err-unauthorized)
    
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-info { status: new-status })
    )
    
    (ok new-status)
  )
)

;; Update mileage
(define-public (update-mileage (vehicle-id uint) (new-mileage uint))
  (let 
    (
      (vehicle-info (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
    )
    
    (asserts! (>= new-mileage (get mileage vehicle-info)) err-invalid-data)
    
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-info { mileage: new-mileage })
    )
    
    (ok new-mileage)
  )
)

;; Read-only functions

;; Get vehicle info
(define-read-only (get-vehicle-info (vehicle-id uint))
  (map-get? vehicles { vehicle-id: vehicle-id })
)

;; Get vehicle availability
(define-read-only (get-vehicle-availability (vehicle-id uint))
  (map-get? vehicle-availability { vehicle-id: vehicle-id })
)

;; Get vehicle maintenance record
(define-read-only (get-maintenance-record (vehicle-id uint) (maintenance-id uint))
  (map-get? vehicle-maintenance { vehicle-id: vehicle-id, maintenance-id: maintenance-id })
)

;; Get vehicle insurance
(define-read-only (get-vehicle-insurance (vehicle-id uint))
  (map-get? vehicle-insurance { vehicle-id: vehicle-id })
)

;; Get owner vehicles
(define-read-only (get-owner-vehicles (owner principal))
  (map-get? owner-vehicles { owner: owner })
)

;; Get total vehicles
(define-read-only (get-total-vehicles)
  (var-get total-vehicles)
)

;; Get maintenance reserve
(define-read-only (get-maintenance-reserve)
  (var-get maintenance-reserve)
)

;; Check if vehicle is available
(define-read-only (is-vehicle-available (vehicle-id uint))
  (match (map-get? vehicle-availability { vehicle-id: vehicle-id })
    availability (and 
                  (get available availability)
                  (is-none (get current-user availability)))
    false
  )
)

;; Get vehicle status
(define-read-only (get-vehicle-status (vehicle-id uint))
  (match (map-get? vehicles { vehicle-id: vehicle-id })
    vehicle-info (get status vehicle-info)
    "not-found"
  )
)


;; title: fleet-management
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

