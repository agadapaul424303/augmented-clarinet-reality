;; Dynamic Notation Renderer Contract
;; Projects sheet music, fingering charts, and performance indicators directly onto the musician's field of view,
;; adapting display based on head position and eye tracking.

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-NOTATION (err u101))
(define-constant ERR-INVALID-POSITION (err u102))
(define-constant ERR-DISPLAY-NOT-FOUND (err u103))
(define-constant ERR-INVALID-TRACKING-DATA (err u104))
(define-constant ERR-SESSION-NOT-ACTIVE (err u105))
(define-constant ERR-INVALID-CALIBRATION (err u106))

;; Display types
(define-constant DISPLAY-TYPE-SHEET-MUSIC u1)
(define-constant DISPLAY-TYPE-FINGERING-CHART u2)
(define-constant DISPLAY-TYPE-PERFORMANCE-INDICATOR u3)
(define-constant DISPLAY-TYPE-METRONOME u4)

;; Display states
(define-constant DISPLAY-STATE-HIDDEN u0)
(define-constant DISPLAY-STATE-VISIBLE u1)
(define-constant DISPLAY-STATE-HIGHLIGHTED u2)
(define-constant DISPLAY-STATE-TRANSPARENT u3)

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Global display settings
(define-data-var global-brightness uint u80)
(define-data-var global-opacity uint u100)
(define-data-var auto-adjust-enabled bool true)

;; Session tracking
(define-data-var active-sessions uint u0)
(define-data-var total-render-requests uint u0)

;; Music notation storage - stores musical pieces and their metadata
(define-map music-notations
  uint ;; notation-id
  {
    title: (string-ascii 64),
    composer: (string-ascii 32),
    key-signature: (string-ascii 8),
    time-signature: (string-ascii 8),
    tempo: uint,
    difficulty-level: uint,
    total-measures: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Display elements - manages individual AR display components
(define-map display-elements
  uint ;; element-id
  {
    notation-id: uint,
    display-type: uint,
    position-x: int,
    position-y: int,
    position-z: int,
    scale-factor: uint,
    rotation-x: int,
    rotation-y: int,
    rotation-z: int,
    opacity: uint,
    state: uint,
    last-updated: uint
  }
)

;; User sessions - tracks active AR sessions
(define-map user-sessions
  principal ;; user
  {
    session-id: uint,
    active-notation: uint,
    start-time: uint,
    last-activity: uint,
    head-position-x: int,
    head-position-y: int,
    head-position-z: int,
    eye-tracking-x: int,
    eye-tracking-y: int,
    calibration-status: bool,
    display-preferences: uint
  }
)

;; Tracking calibration data
(define-map calibration-data
  principal ;; user
  {
    reference-point-x: int,
    reference-point-y: int,
    reference-point-z: int,
    tracking-sensitivity: uint,
    adjustment-factor-x: int,
    adjustment-factor-y: int,
    adjustment-factor-z: int,
    calibrated-at: uint,
    is-valid: bool
  }
)

;; Performance metrics tracking
(define-map performance-metrics
  { user: principal, notation-id: uint }
  {
    total-practice-time: uint,
    accuracy-score: uint,
    tempo-consistency: uint,
    last-practice: uint,
    practice-count: uint,
    best-performance: uint
  }
)

;; Create a new music notation entry
(define-public (create-notation 
    (title (string-ascii 64))
    (composer (string-ascii 32))
    (key-signature (string-ascii 8))
    (time-signature (string-ascii 8))
    (tempo uint)
    (difficulty-level uint)
    (total-measures uint)
  )
  (let (
    (notation-id (+ (var-get total-render-requests) u1))
  )
    (asserts! (> (len title) u0) ERR-INVALID-NOTATION)
    (asserts! (and (>= difficulty-level u1) (<= difficulty-level u10)) ERR-INVALID-NOTATION)
    (asserts! (> total-measures u0) ERR-INVALID-NOTATION)
    
    (map-set music-notations notation-id {
      title: title,
      composer: composer,
      key-signature: key-signature,
      time-signature: time-signature,
      tempo: tempo,
      difficulty-level: difficulty-level,
      total-measures: total-measures,
      created-by: tx-sender,
      created-at: stacks-block-height
    })
    
    (var-set total-render-requests notation-id)
    (ok notation-id)
  )
)

;; Start a new AR practice session
(define-public (start-session (notation-id uint))
  (let (
    (session-id (+ (var-get active-sessions) u1))
  )
    (asserts! (is-some (map-get? music-notations notation-id)) ERR-INVALID-NOTATION)
    
    (map-set user-sessions tx-sender {
      session-id: session-id,
      active-notation: notation-id,
      start-time: stacks-block-height,
      last-activity: stacks-block-height,
      head-position-x: 0,
      head-position-y: 0,
      head-position-z: 0,
      eye-tracking-x: 0,
      eye-tracking-y: 0,
      calibration-status: false,
      display-preferences: u0
    })
    
    (var-set active-sessions session-id)
    (ok session-id)
  )
)

;; Update head position and eye tracking data
(define-public (update-tracking-data
    (head-x int)
    (head-y int)
    (head-z int)
    (eye-x int)
    (eye-y int)
  )
  (let (
    (session-data (unwrap! (map-get? user-sessions tx-sender) ERR-SESSION-NOT-ACTIVE))
  )
    (asserts! (and (>= head-x -1000) (<= head-x 1000)) ERR-INVALID-TRACKING-DATA)
    (asserts! (and (>= head-y -1000) (<= head-y 1000)) ERR-INVALID-TRACKING-DATA)
    (asserts! (and (>= head-z -1000) (<= head-z 1000)) ERR-INVALID-TRACKING-DATA)
    
    (begin
      (map-set user-sessions tx-sender (merge session-data {
        head-position-x: head-x,
        head-position-y: head-y,
        head-position-z: head-z,
        eye-tracking-x: eye-x,
        eye-tracking-y: eye-y,
        last-activity: stacks-block-height
      }))
      
      ;; Auto-adjust display elements if enabled
      (if (var-get auto-adjust-enabled)
        (unwrap-panic (auto-adjust-display))
        true
      )
      
      (ok true)
    )
  )
)

;; Create and position a display element
(define-public (create-display-element
    (notation-id uint)
    (display-type uint)
    (pos-x int)
    (pos-y int)
    (pos-z int)
    (scale uint)
  )
  (let (
    (element-id (+ (var-get total-render-requests) u1))
    (session-data (unwrap! (map-get? user-sessions tx-sender) ERR-SESSION-NOT-ACTIVE))
  )
    (asserts! (is-some (map-get? music-notations notation-id)) ERR-INVALID-NOTATION)
    (asserts! (or (is-eq display-type DISPLAY-TYPE-SHEET-MUSIC)
                  (is-eq display-type DISPLAY-TYPE-FINGERING-CHART)
                  (is-eq display-type DISPLAY-TYPE-PERFORMANCE-INDICATOR)
                  (is-eq display-type DISPLAY-TYPE-METRONOME)) ERR-INVALID-NOTATION)
    
    (map-set display-elements element-id {
      notation-id: notation-id,
      display-type: display-type,
      position-x: pos-x,
      position-y: pos-y,
      position-z: pos-z,
      scale-factor: scale,
      rotation-x: 0,
      rotation-y: 0,
      rotation-z: 0,
      opacity: (var-get global-opacity),
      state: DISPLAY-STATE-VISIBLE,
      last-updated: stacks-block-height
    })
    
    (ok element-id)
  )
)

;; Calibrate tracking system
(define-public (calibrate-tracking
    (ref-x int)
    (ref-y int)
    (ref-z int)
    (sensitivity uint)
  )
  (begin
    (asserts! (is-some (map-get? user-sessions tx-sender)) ERR-SESSION-NOT-ACTIVE)
    (asserts! (and (>= sensitivity u1) (<= sensitivity u100)) ERR-INVALID-CALIBRATION)
    
    (map-set calibration-data tx-sender {
      reference-point-x: ref-x,
      reference-point-y: ref-y,
      reference-point-z: ref-z,
      tracking-sensitivity: sensitivity,
      adjustment-factor-x: 0,
      adjustment-factor-y: 0,
      adjustment-factor-z: 0,
      calibrated-at: stacks-block-height,
      is-valid: true
    })
    
    ;; Update session calibration status
    (let (
      (session-data (unwrap! (map-get? user-sessions tx-sender) ERR-SESSION-NOT-ACTIVE))
    )
      (map-set user-sessions tx-sender (merge session-data {
        calibration-status: true
      }))
    )
    
    (ok true)
  )
)

;; Update display element properties
(define-public (update-display-element
    (element-id uint)
    (new-opacity uint)
    (new-state uint)
    (new-scale uint)
  )
  (let (
    (element-data (unwrap! (map-get? display-elements element-id) ERR-DISPLAY-NOT-FOUND))
  )
    (asserts! (is-some (map-get? user-sessions tx-sender)) ERR-SESSION-NOT-ACTIVE)
    (asserts! (<= new-opacity u100) ERR-INVALID-POSITION)
    (asserts! (<= new-state u3) ERR-INVALID-POSITION)
    
    (map-set display-elements element-id (merge element-data {
      opacity: new-opacity,
      state: new-state,
      scale-factor: new-scale,
      last-updated: stacks-block-height
    }))
    
    (ok true)
  )
)

;; Private function to auto-adjust display based on head tracking
(define-private (auto-adjust-display)
  (let (
    (session-data (unwrap! (map-get? user-sessions tx-sender) ERR-SESSION-NOT-ACTIVE))
    (calibration (map-get? calibration-data tx-sender))
  )
    (if (is-some calibration)
      (let (
        (cal-data (unwrap-panic calibration))
        (head-x (get head-position-x session-data))
        (head-y (get head-position-y session-data))
      )
        ;; Adjust display opacity based on head position
        (if (> (if (>= head-x 0) head-x (- head-x)) 300)
          (var-set global-opacity u60)
          (var-set global-opacity u100)
        )
        (ok true)
      )
      (ok true)
    )
  )
)

;; End practice session and record metrics
(define-public (end-session (accuracy-score uint) (practice-duration uint))
  (let (
    (session-data (unwrap! (map-get? user-sessions tx-sender) ERR-SESSION-NOT-ACTIVE))
    (notation-id (get active-notation session-data))
    (metric-key { user: tx-sender, notation-id: notation-id })
  )
    (asserts! (<= accuracy-score u100) ERR-INVALID-NOTATION)
    
    ;; Update or create performance metrics
    (match (map-get? performance-metrics metric-key)
      existing-metrics
        (map-set performance-metrics metric-key (merge existing-metrics {
          total-practice-time: (+ (get total-practice-time existing-metrics) practice-duration),
          accuracy-score: accuracy-score,
          last-practice: stacks-block-height,
          practice-count: (+ (get practice-count existing-metrics) u1),
          best-performance: (if (> accuracy-score (get best-performance existing-metrics)) accuracy-score (get best-performance existing-metrics))
        }))
      (map-set performance-metrics metric-key {
        total-practice-time: practice-duration,
        accuracy-score: accuracy-score,
        tempo-consistency: u0,
        last-practice: stacks-block-height,
        practice-count: u1,
        best-performance: accuracy-score
      })
    )
    
    ;; Clear session
    (map-delete user-sessions tx-sender)
    (ok true)
  )
)

;; Read-only functions

;; Get notation details
(define-read-only (get-notation (notation-id uint))
  (map-get? music-notations notation-id)
)

;; Get user session info
(define-read-only (get-session-info (user principal))
  (map-get? user-sessions user)
)

;; Get display element info
(define-read-only (get-display-element (element-id uint))
  (map-get? display-elements element-id)
)

;; Get user's calibration data
(define-read-only (get-calibration-data (user principal))
  (map-get? calibration-data user)
)

;; Get performance metrics
(define-read-only (get-performance-metrics (user principal) (notation-id uint))
  (map-get? performance-metrics { user: user, notation-id: notation-id })
)

;; Get global settings
(define-read-only (get-global-settings)
  {
    brightness: (var-get global-brightness),
    opacity: (var-get global-opacity),
    auto-adjust: (var-get auto-adjust-enabled),
    active-sessions: (var-get active-sessions),
    total-requests: (var-get total-render-requests)
  }
)

;; Check if user has active session
(define-read-only (has-active-session (user principal))
  (is-some (map-get? user-sessions user))
)

;; Admin functions

;; Update global display settings (owner only)
(define-public (update-global-settings (brightness uint) (opacity uint) (auto-adjust bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (asserts! (<= brightness u100) ERR-INVALID-POSITION)
    (asserts! (<= opacity u100) ERR-INVALID-POSITION)
    
    (var-set global-brightness brightness)
    (var-set global-opacity opacity)
    (var-set auto-adjust-enabled auto-adjust)
    (ok true)
  )
)
