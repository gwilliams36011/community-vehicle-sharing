;; Usage Coordination Contract
;; Coordinate vehicle reservations and usage scheduling

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-data (err u203))
(define-constant err-vehicle-unavailable (err u204))
(define-constant err-reservation-conflict (err u205))
(define-constant err-trip-active (err u206))

;; Data variables
(define-data-var total-reservations uint u0)
(define-data-var total-trips uint u0)
(define-data-var usage-fee uint u500000) ;; 0.5 STX per hour

;; Data maps
(define-map member-profiles
  { member: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    license-expiry: uint,
    phone: (string-ascii 20),
    emergency-contact: (string-ascii 100),
    total-trips: uint,
    total-miles: uint,
    rating: uint, ;; 1-100 scale
    member-since: uint,
    active: bool
  }
)

(define-map reservations
  { reservation-id: uint }
  {
    member: principal,
    vehicle-id: uint,
    start-time: uint,
    end-time: uint,
    purpose: (string-ascii 200),
    estimated-miles: uint,
    status: (string-ascii 20), ;; "pending", "confirmed", "active", "completed", "cancelled"
    created-at: uint,
    cost: uint
  }
)

(define-map trips
  { trip-id: uint }
  {
    reservation-id: uint,
    member: principal,
    vehicle-id: uint,
    start-time: uint,
    end-time: (optional uint),
    start-mileage: uint,
    end-mileage: (optional uint),
    fuel-start: uint,
    fuel-end: (optional uint),
    total-cost: uint,
    status: (string-ascii 20) ;; "in-progress", "completed", "incident"
  }
)

(define-map vehicle-schedule
  { vehicle-id: uint, time-slot: uint }
  { reserved: bool, member: (optional principal), reservation-id: (optional uint) }
)

(define-map member-statistics
  { member: principal }
  {
    successful-trips: uint,
    cancelled-reservations: uint,
    late-returns: uint,
    incidents: uint,
    fuel-efficiency-score: uint
  }
)

;; Public functions

;; Register as member
(define-public (register-member 
    (name (string-ascii 100))
    (license-number (string-ascii 50))
    (license-expiry uint)
    (phone (string-ascii 20))
    (emergency-contact (string-ascii 100))
  )
  (let 
    (
      (existing-member (map-get? member-profiles { member: tx-sender }))
    )
    
    (asserts! (is-none existing-member) err-invalid-data)
    (asserts! (> (len name) u0) err-invalid-data)
    (asserts! (> (len license-number) u0) err-invalid-data)
    (asserts! (> license-expiry block-height) err-invalid-data)
    
    ;; Register member
    (map-set member-profiles
      { member: tx-sender }
      {
        name: name,
        license-number: license-number,
        license-expiry: license-expiry,
        phone: phone,
        emergency-contact: emergency-contact,
        total-trips: u0,
        total-miles: u0,
        rating: u100, ;; Start with perfect rating
        member-since: block-height,
        active: true
      }
    )
    
    ;; Initialize statistics
    (map-set member-statistics
      { member: tx-sender }
      {
        successful-trips: u0,
        cancelled-reservations: u0,
        late-returns: u0,
        incidents: u0,
        fuel-efficiency-score: u100
      }
    )
    
    (ok tx-sender)
  )
)

;; Make reservation
(define-public (make-reservation 
    (vehicle-id uint)
    (start-time uint)
    (end-time uint)
    (purpose (string-ascii 200))
    (estimated-miles uint)
  )
  (let 
    (
      (reservation-id (+ (var-get total-reservations) u1))
      (member-info (unwrap! (map-get? member-profiles { member: tx-sender }) err-not-found))
      (duration-hours (/ (- end-time start-time) u60)) ;; Assuming blocks represent minutes
      (total-cost (* duration-hours (var-get usage-fee)))
    )
    
    (asserts! (get active member-info) err-unauthorized)
    (asserts! (> start-time block-height) err-invalid-data)
    (asserts! (> end-time start-time) err-invalid-data)
    (asserts! (> estimated-miles u0) err-invalid-data)
    
    ;; Check vehicle availability
    (asserts! (is-vehicle-available-for-period vehicle-id start-time end-time) err-vehicle-unavailable)
    
    ;; Pay reservation fee
    (try! (stx-transfer? total-cost tx-sender contract-owner))
    
    ;; Create reservation
    (map-set reservations
      { reservation-id: reservation-id }
      {
        member: tx-sender,
        vehicle-id: vehicle-id,
        start-time: start-time,
        end-time: end-time,
        purpose: purpose,
        estimated-miles: estimated-miles,
        status: "confirmed",
        created-at: block-height,
        cost: total-cost
      }
    )
    
    ;; Block time slots
    (map-set vehicle-schedule
      { vehicle-id: vehicle-id, time-slot: start-time }
      { reserved: true, member: (some tx-sender), reservation-id: (some reservation-id) }
    )
    
    (var-set total-reservations reservation-id)
    (ok reservation-id)
  )
)

;; Start trip
(define-public (start-trip 
    (reservation-id uint)
    (start-mileage uint)
    (fuel-level uint)
  )
  (let 
    (
      (reservation-info (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
      (trip-id (+ (var-get total-trips) u1))
    )
    
    (asserts! (is-eq tx-sender (get member reservation-info)) err-unauthorized)
    (asserts! (is-eq (get status reservation-info) "confirmed") err-invalid-data)
    (asserts! (>= block-height (get start-time reservation-info)) err-invalid-data)
    (asserts! (> fuel-level u0) err-invalid-data)
    
    ;; Update reservation status
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation-info { status: "active" })
    )
    
    ;; Create trip record
    (map-set trips
      { trip-id: trip-id }
      {
        reservation-id: reservation-id,
        member: tx-sender,
        vehicle-id: (get vehicle-id reservation-info),
        start-time: block-height,
        end-time: none,
        start-mileage: start-mileage,
        end-mileage: none,
        fuel-start: fuel-level,
        fuel-end: none,
        total-cost: (get cost reservation-info),
        status: "in-progress"
      }
    )
    
    (var-set total-trips trip-id)
    (ok trip-id)
  )
)

;; End trip
(define-public (end-trip 
    (trip-id uint)
    (end-mileage uint)
    (fuel-level uint)
  )
  (let 
    (
      (trip-info (unwrap! (map-get? trips { trip-id: trip-id }) err-not-found))
      (reservation-info (unwrap! (map-get? reservations { reservation-id: (get reservation-id trip-info) }) err-not-found))
      (member-info (unwrap! (map-get? member-profiles { member: tx-sender }) err-not-found))
      (miles-driven (- end-mileage (get start-mileage trip-info)))
      (member-stats (default-to
        { successful-trips: u0, cancelled-reservations: u0, late-returns: u0, incidents: u0, fuel-efficiency-score: u100 }
        (map-get? member-statistics { member: tx-sender })
      ))
    )
    
    (asserts! (is-eq tx-sender (get member trip-info)) err-unauthorized)
    (asserts! (is-eq (get status trip-info) "in-progress") err-invalid-data)
    (asserts! (>= end-mileage (get start-mileage trip-info)) err-invalid-data)
    
    ;; Update trip
    (map-set trips
      { trip-id: trip-id }
      (merge trip-info {
        end-time: (some block-height),
        end-mileage: (some end-mileage),
        fuel-end: (some fuel-level),
        status: "completed"
      })
    )
    
    ;; Update reservation
    (map-set reservations
      { reservation-id: (get reservation-id trip-info) }
      (merge reservation-info { status: "completed" })
    )
    
    ;; Update member profile
    (map-set member-profiles
      { member: tx-sender }
      (merge member-info {
        total-trips: (+ (get total-trips member-info) u1),
        total-miles: (+ (get total-miles member-info) miles-driven)
      })
    )
    
    ;; Update member statistics
    (map-set member-statistics
      { member: tx-sender }
      (merge member-stats {
        successful-trips: (+ (get successful-trips member-stats) u1)
      })
    )
    
    ;; Clear vehicle schedule
    (map-set vehicle-schedule
      { vehicle-id: (get vehicle-id trip-info), time-slot: (get start-time reservation-info) }
      { reserved: false, member: none, reservation-id: none }
    )
    
    (ok miles-driven)
  )
)

;; Cancel reservation
(define-public (cancel-reservation (reservation-id uint))
  (let 
    (
      (reservation-info (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
      (member-stats (default-to
        { successful-trips: u0, cancelled-reservations: u0, late-returns: u0, incidents: u0, fuel-efficiency-score: u100 }
        (map-get? member-statistics { member: tx-sender })
      ))
    )
    
    (asserts! (is-eq tx-sender (get member reservation-info)) err-unauthorized)
    (asserts! (is-eq (get status reservation-info) "confirmed") err-invalid-data)
    
    ;; Update reservation status
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation-info { status: "cancelled" })
    )
    
    ;; Update member statistics
    (map-set member-statistics
      { member: tx-sender }
      (merge member-stats {
        cancelled-reservations: (+ (get cancelled-reservations member-stats) u1)
      })
    )
    
    ;; Clear vehicle schedule
    (map-set vehicle-schedule
      { vehicle-id: (get vehicle-id reservation-info), time-slot: (get start-time reservation-info) }
      { reserved: false, member: none, reservation-id: none }
    )
    
    ;; Refund 50% of cost for cancellations
    (try! (stx-transfer? (/ (get cost reservation-info) u2) contract-owner tx-sender))
    
    (ok reservation-id)
  )
)

;; Private functions
(define-private (is-vehicle-available-for-period (vehicle-id uint) (start-time uint) (end-time uint))
  (match (map-get? vehicle-schedule { vehicle-id: vehicle-id, time-slot: start-time })
    schedule-info (not (get reserved schedule-info))
    true ;; No existing schedule means available
  )
)

;; Read-only functions

;; Get member profile
(define-read-only (get-member-profile (member principal))
  (map-get? member-profiles { member: member })
)

;; Get reservation info
(define-read-only (get-reservation-info (reservation-id uint))
  (map-get? reservations { reservation-id: reservation-id })
)

;; Get trip info
(define-read-only (get-trip-info (trip-id uint))
  (map-get? trips { trip-id: trip-id })
)

;; Get member statistics
(define-read-only (get-member-statistics (member principal))
  (map-get? member-statistics { member: member })
)

;; Get vehicle schedule
(define-read-only (get-vehicle-schedule (vehicle-id uint) (time-slot uint))
  (map-get? vehicle-schedule { vehicle-id: vehicle-id, time-slot: time-slot })
)

;; Get total reservations
(define-read-only (get-total-reservations)
  (var-get total-reservations)
)

;; Get total trips
(define-read-only (get-total-trips)
  (var-get total-trips)
)

;; Check if member is active
(define-read-only (is-member-active (member principal))
  (match (map-get? member-profiles { member: member })
    profile (get active profile)
    false
  )
)


;; title: usage-coordination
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

