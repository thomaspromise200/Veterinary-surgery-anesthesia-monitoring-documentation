;; Anesthesia Monitoring Coordinator Smart Contract
;; Record anesthetic parameters, document vital signs, track drug administration,
;; identify complications, and ensure patient safety

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-session-not-found (err u102))
(define-constant err-session-already-exists (err u103))
(define-constant err-session-closed (err u104))
(define-constant err-invalid-vital-signs (err u105))
(define-constant err-invalid-drug-data (err u106))
(define-constant err-personnel-not-found (err u107))
(define-constant err-already-authorized (err u108))

;; Data Variables
(define-data-var session-counter uint u0)
(define-data-var vital-signs-counter uint u0)
(define-data-var drug-admin-counter uint u0)
(define-data-var event-counter uint u0)

;; Data Maps

;; Authorized personnel with roles
(define-map authorized-personnel
  { personnel-address: principal }
  {
    role: (string-ascii 50),
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    authorized-at: uint,
    is-active: bool
  }
)

;; Anesthesia monitoring sessions
(define-map anesthesia-sessions
  { session-id: uint }
  {
    patient-id: (string-ascii 100),
    patient-species: (string-ascii 50),
    patient-weight: uint,
    procedure-type: (string-ascii 200),
    monitoring-personnel: principal,
    start-time: uint,
    end-time: (optional uint),
    session-status: (string-ascii 20),
    emergency-flag: bool,
    complications-noted: bool,
    created-by: principal
  }
)

;; Vital signs records
(define-map vital-signs-records
  { record-id: uint }
  {
    session-id: uint,
    heart-rate: uint,
    respiratory-rate: uint,
    systolic-bp: uint,
    diastolic-bp: uint,
    oxygen-saturation: uint,
    temperature: uint,
    timestamp: uint,
    recorded-by: principal,
    abnormal-flag: bool,
    notes: (string-ascii 500)
  }
)

;; Drug administration logs
(define-map drug-administration-logs
  { admin-id: uint }
  {
    session-id: uint,
    drug-name: (string-ascii 100),
    dosage: uint,
    dosage-unit: (string-ascii 20),
    route: (string-ascii 50),
    administration-time: uint,
    administered-by: principal,
    indication: (string-ascii 300),
    drug-category: (string-ascii 50)
  }
)

;; Anesthetic events
(define-map anesthetic-events
  { event-id: uint }
  {
    session-id: uint,
    event-type: (string-ascii 100),
    event-description: (string-ascii 500),
    event-time: uint,
    severity: (string-ascii 20),
    documented-by: principal,
    intervention-required: bool,
    intervention-performed: (optional (string-ascii 500))
  }
)

;; Session to vital signs mapping
(define-map session-vital-signs
  { session-id: uint, index: uint }
  { record-id: uint }
)

;; Session to drug administration mapping
(define-map session-drug-logs
  { session-id: uint, index: uint }
  { admin-id: uint }
)

;; Session to events mapping
(define-map session-events
  { session-id: uint, index: uint }
  { event-id: uint }
)

;; Counters for session-specific records
(define-map session-vital-signs-count
  { session-id: uint }
  { count: uint }
)

(define-map session-drug-logs-count
  { session-id: uint }
  { count: uint }
)

(define-map session-events-count
  { session-id: uint }
  { count: uint }
)

;; Private Functions

(define-private (is-authorized (address principal))
  (match (map-get? authorized-personnel { personnel-address: address })
    personnel (get is-active personnel)
    false
  )
)

(define-private (is-session-open (session-id uint))
  (match (map-get? anesthesia-sessions { session-id: session-id })
    session (is-eq (get session-status session) "active")
    false
  )
)

(define-private (increment-session-vital-signs-count (session-id uint))
  (let
    (
      (current-count (default-to u0 (get count (map-get? session-vital-signs-count { session-id: session-id }))))
    )
    (map-set session-vital-signs-count
      { session-id: session-id }
      { count: (+ current-count u1) }
    )
    current-count
  )
)

(define-private (increment-session-drug-logs-count (session-id uint))
  (let
    (
      (current-count (default-to u0 (get count (map-get? session-drug-logs-count { session-id: session-id }))))
    )
    (map-set session-drug-logs-count
      { session-id: session-id }
      { count: (+ current-count u1) }
    )
    current-count
  )
)

(define-private (increment-session-events-count (session-id uint))
  (let
    (
      (current-count (default-to u0 (get count (map-get? session-events-count { session-id: session-id }))))
    )
    (map-set session-events-count
      { session-id: session-id }
      { count: (+ current-count u1) }
    )
    current-count
  )
)

;; Public Functions

;; Authorize personnel to monitor anesthesia
(define-public (authorize-personnel (personnel principal) (role (string-ascii 50)) (name (string-ascii 100)) (license (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-personnel { personnel-address: personnel })) err-already-authorized)
    (ok (map-set authorized-personnel
      { personnel-address: personnel }
      {
        role: role,
        name: name,
        license-number: license,
        authorized-at: block-height,
        is-active: true
      }
    ))
  )
)

;; Revoke personnel authorization
(define-public (revoke-authorization (personnel principal))
  (let
    (
      (personnel-data (unwrap! (map-get? authorized-personnel { personnel-address: personnel }) err-personnel-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-personnel
      { personnel-address: personnel }
      (merge personnel-data { is-active: false })
    ))
  )
)

;; Create new anesthesia monitoring session
(define-public (create-anesthesia-session 
  (patient-id (string-ascii 100))
  (species (string-ascii 50))
  (weight uint)
  (procedure (string-ascii 200))
)
  (let
    (
      (new-session-id (+ (var-get session-counter) u1))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (var-set session-counter new-session-id)
    (ok (map-set anesthesia-sessions
      { session-id: new-session-id }
      {
        patient-id: patient-id,
        patient-species: species,
        patient-weight: weight,
        procedure-type: procedure,
        monitoring-personnel: tx-sender,
        start-time: block-height,
        end-time: none,
        session-status: "active",
        emergency-flag: false,
        complications-noted: false,
        created-by: tx-sender
      }
    ))
  )
)

;; Record vital signs during anesthesia
(define-public (record-vital-signs
  (session-id uint)
  (heart-rate uint)
  (respiratory-rate uint)
  (systolic-bp uint)
  (diastolic-bp uint)
  (oxygen-sat uint)
  (temp uint)
  (notes (string-ascii 500))
)
  (let
    (
      (new-record-id (+ (var-get vital-signs-counter) u1))
      (session (unwrap! (map-get? anesthesia-sessions { session-id: session-id }) err-session-not-found))
      (abnormal (or (or (< heart-rate u40) (> heart-rate u180))
                    (or (< oxygen-sat u90) (> temp u1050))))
      (vital-index (increment-session-vital-signs-count session-id))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (is-session-open session-id) err-session-closed)
    (asserts! (and (> heart-rate u0) (> respiratory-rate u0)) err-invalid-vital-signs)
    (var-set vital-signs-counter new-record-id)
    (map-set vital-signs-records
      { record-id: new-record-id }
      {
        session-id: session-id,
        heart-rate: heart-rate,
        respiratory-rate: respiratory-rate,
        systolic-bp: systolic-bp,
        diastolic-bp: diastolic-bp,
        oxygen-saturation: oxygen-sat,
        temperature: temp,
        timestamp: block-height,
        recorded-by: tx-sender,
        abnormal-flag: abnormal,
        notes: notes
      }
    )
    (map-set session-vital-signs
      { session-id: session-id, index: vital-index }
      { record-id: new-record-id }
    )
    (if abnormal
      (map-set anesthesia-sessions
        { session-id: session-id }
        (merge session { emergency-flag: true })
      )
      true
    )
    (ok new-record-id)
  )
)

;; Log drug administration
(define-public (log-drug-administration
  (session-id uint)
  (drug-name (string-ascii 100))
  (dosage uint)
  (unit (string-ascii 20))
  (route (string-ascii 50))
  (indication (string-ascii 300))
  (category (string-ascii 50))
)
  (let
    (
      (new-admin-id (+ (var-get drug-admin-counter) u1))
      (session (unwrap! (map-get? anesthesia-sessions { session-id: session-id }) err-session-not-found))
      (drug-index (increment-session-drug-logs-count session-id))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (is-session-open session-id) err-session-closed)
    (asserts! (> dosage u0) err-invalid-drug-data)
    (var-set drug-admin-counter new-admin-id)
    (map-set drug-administration-logs
      { admin-id: new-admin-id }
      {
        session-id: session-id,
        drug-name: drug-name,
        dosage: dosage,
        dosage-unit: unit,
        route: route,
        administration-time: block-height,
        administered-by: tx-sender,
        indication: indication,
        drug-category: category
      }
    )
    (map-set session-drug-logs
      { session-id: session-id, index: drug-index }
      { admin-id: new-admin-id }
    )
    (ok new-admin-id)
  )
)

;; Document anesthetic event
(define-public (document-anesthetic-event
  (session-id uint)
  (event-type (string-ascii 100))
  (description (string-ascii 500))
  (severity (string-ascii 20))
  (intervention-required bool)
  (intervention (optional (string-ascii 500)))
)
  (let
    (
      (new-event-id (+ (var-get event-counter) u1))
      (session (unwrap! (map-get? anesthesia-sessions { session-id: session-id }) err-session-not-found))
      (event-index (increment-session-events-count session-id))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (is-session-open session-id) err-session-closed)
    (var-set event-counter new-event-id)
    (map-set anesthetic-events
      { event-id: new-event-id }
      {
        session-id: session-id,
        event-type: event-type,
        event-description: description,
        event-time: block-height,
        severity: severity,
        documented-by: tx-sender,
        intervention-required: intervention-required,
        intervention-performed: intervention
      }
    )
    (map-set session-events
      { session-id: session-id, index: event-index }
      { event-id: new-event-id }
    )
    (if (is-eq severity "critical")
      (map-set anesthesia-sessions
        { session-id: session-id }
        (merge session { emergency-flag: true, complications-noted: true })
      )
      true
    )
    (ok new-event-id)
  )
)

;; Flag complication during anesthesia
(define-public (flag-complication (session-id uint) (complication-notes (string-ascii 500)))
  (let
    (
      (session (unwrap! (map-get? anesthesia-sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (is-session-open session-id) err-session-closed)
    (document-anesthetic-event
      session-id
      "Complication"
      complication-notes
      "critical"
      true
      (some "Emergency intervention initiated")
    )
  )
)

;; Close anesthesia monitoring session
(define-public (close-anesthesia-session (session-id uint) (final-notes (string-ascii 500)))
  (let
    (
      (session (unwrap! (map-get? anesthesia-sessions { session-id: session-id }) err-session-not-found))
    )
    (asserts! (is-authorized tx-sender) err-not-authorized)
    (asserts! (is-session-open session-id) err-session-closed)
    (map-set anesthesia-sessions
      { session-id: session-id }
      (merge session {
        end-time: (some block-height),
        session-status: "closed"
      })
    )
    (document-anesthetic-event
      session-id
      "Session Closed"
      final-notes
      "info"
      false
      none
    )
  )
)

;; Read-only Functions

;; Get session details
(define-read-only (get-session-details (session-id uint))
  (map-get? anesthesia-sessions { session-id: session-id })
)

;; Get vital signs record
(define-read-only (get-vital-signs-record (record-id uint))
  (map-get? vital-signs-records { record-id: record-id })
)

;; Get drug administration log
(define-read-only (get-drug-administration-log (admin-id uint))
  (map-get? drug-administration-logs { admin-id: admin-id })
)

;; Get anesthetic event
(define-read-only (get-anesthetic-event (event-id uint))
  (map-get? anesthetic-events { event-id: event-id })
)

;; Get personnel authorization
(define-read-only (get-personnel-authorization (personnel principal))
  (map-get? authorized-personnel { personnel-address: personnel })
)

;; Get current session counter
(define-read-only (get-session-counter)
  (var-get session-counter)
)

;; Get vital signs count for session
(define-read-only (get-session-vital-signs-count (session-id uint))
  (default-to u0 (get count (map-get? session-vital-signs-count { session-id: session-id })))
)

;; Get drug logs count for session
(define-read-only (get-session-drug-logs-count (session-id uint))
  (default-to u0 (get count (map-get? session-drug-logs-count { session-id: session-id })))
)

;; Get events count for session
(define-read-only (get-session-events-count (session-id uint))
  (default-to u0 (get count (map-get? session-events-count { session-id: session-id })))
)

;; Check if personnel is authorized
(define-read-only (check-authorization (personnel principal))
  (is-authorized personnel)
)

;; Check if session is open
(define-read-only (check-session-status (session-id uint))
  (is-session-open session-id)
)


;; title: anesthesia-monitoring-coordinator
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

