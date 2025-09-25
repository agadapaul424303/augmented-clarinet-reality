;; Gesture Performance Controller Contract
;; Recognizes hand and body gestures to control practice tools, record sessions, 
;; and adjust AR display elements without interrupting clarinet performance.

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-INVALID-GESTURE (err u201))
(define-constant ERR-INVALID-RECORDING (err u202))
(define-constant ERR-SESSION-NOT-FOUND (err u203))
(define-constant ERR-GESTURE-NOT-FOUND (err u204))
(define-constant ERR-INVALID-CONTROL-COMMAND (err u205))
(define-constant ERR-RECORDING-IN-PROGRESS (err u206))
(define-constant ERR-INVALID-GESTURE-DATA (err u207))

;; Gesture types
(define-constant GESTURE-TYPE-HAND u1)
(define-constant GESTURE-TYPE-HEAD u2)
(define-constant GESTURE-TYPE-BODY u3)
(define-constant GESTURE-TYPE-EYE u4)

;; Gesture commands
(define-constant GESTURE-CMD-START-RECORDING u10)
(define-constant GESTURE-CMD-STOP-RECORDING u11)
(define-constant GESTURE-CMD-PAUSE-RECORDING u12)
(define-constant GESTURE-CMD-INCREASE-TEMPO u13)
(define-constant GESTURE-CMD-DECREASE-TEMPO u14)
(define-constant GESTURE-CMD-TOGGLE-METRONOME u15)
(define-constant GESTURE-CMD-ADJUST-BRIGHTNESS u16)
(define-constant GESTURE-CMD-NEXT-PAGE u17)
(define-constant GESTURE-CMD-PREV-PAGE u18)
(define-constant GESTURE-CMD-ZOOM-IN u19)
(define-constant GESTURE-CMD-ZOOM-OUT u20)

;; Recording states
(define-constant RECORDING-STATE-IDLE u0)
(define-constant RECORDING-STATE-ACTIVE u1)
(define-constant RECORDING-STATE-PAUSED u2)
(define-constant RECORDING-STATE-STOPPED u3)

;; Contract owner
(define-data-var contract-owner principal tx-sender)

;; Global controller settings
(define-data-var gesture-sensitivity uint u75)
(define-data-var gesture-timeout uint u30)
(define-data-var auto-recognition-enabled bool true)
(define-data-var total-gestures-detected uint u0)

;; Session counters
(define-data-var total-recording-sessions uint u0)
(define-data-var active-recording-sessions uint u0)

;; Gesture patterns - stores recognized gesture configurations
(define-map gesture-patterns
  uint ;; pattern-id
  {
    gesture-type: uint,
    command: uint,
    pattern-data: (list 10 int),
    confidence-threshold: uint,
    duration-min: uint,
    duration-max: uint,
    created-by: principal,
    usage-count: uint,
    last-used: uint
  }
)

;; Active recording sessions - tracks ongoing practice recordings
(define-map recording-sessions
  principal ;; user
  {
    session-id: uint,
    recording-state: uint,
    start-time: uint,
    pause-time: uint,
    total-duration: uint,
    gesture-count: uint,
    commands-executed: uint,
    notation-id: uint,
    quality-score: uint,
    last-gesture-time: uint
  }
)

;; Gesture recognition data - stores detected gesture information
(define-map gesture-detections
  uint ;; detection-id
  {
    user: principal,
    session-id: uint,
    gesture-type: uint,
    position-data: (list 6 int),
    velocity-data: (list 3 int),
    confidence-score: uint,
    detection-time: uint,
    pattern-match: uint,
    command-triggered: uint,
    processing-duration: uint
  }
)

;; Practice tool controls - manages tool states
(define-map practice-tools
  principal ;; user
  {
    metronome-active: bool,
    current-tempo: uint,
    volume-level: uint,
    brightness-level: uint,
    zoom-level: uint,
    page-number: uint,
    auto-page-turn: bool,
    last-control-time: uint,
    tool-preferences: uint
  }
)

;; User gesture profiles - customizable gesture settings per user
(define-map user-gesture-profiles
  principal ;; user
  {
    profile-name: (string-ascii 32),
    custom-gestures: (list 20 uint),
    sensitivity-adjustment: int,
    preferred-commands: (list 10 uint),
    learning-mode: bool,
    gesture-history-size: uint,
    calibration-data: (list 9 int),
    created-at: uint,
    last-updated: uint
  }
)

;; Performance analytics - tracks gesture-based performance data
(define-map performance-analytics
  { user: principal, session-id: uint }
  {
    total-gestures: uint,
    successful-gestures: uint,
    failed-gestures: uint,
    average-response-time: uint,
    gesture-accuracy: uint,
    most-used-gesture: uint,
    session-efficiency: uint,
    improvement-score: uint
  }
)

;; Start a new recording session
(define-public (start-recording-session (notation-id uint))
  (let (
    (session-id (+ (var-get total-recording-sessions) u1))
    (current-time stacks-block-height)
  )
    (asserts! (is-none (map-get? recording-sessions tx-sender)) ERR-RECORDING-IN-PROGRESS)
    
    (map-set recording-sessions tx-sender {
      session-id: session-id,
      recording-state: RECORDING-STATE-ACTIVE,
      start-time: current-time,
      pause-time: u0,
      total-duration: u0,
      gesture-count: u0,
      commands-executed: u0,
      notation-id: notation-id,
      quality-score: u0,
      last-gesture-time: current-time
    })
    
    ;; Initialize practice tools if not exists
    (unwrap! (if (is-none (map-get? practice-tools tx-sender))
      (begin
        (map-set practice-tools tx-sender {
          metronome-active: false,
          current-tempo: u120,
          volume-level: u70,
          brightness-level: u80,
          zoom-level: u100,
          page-number: u1,
          auto-page-turn: false,
          last-control-time: current-time,
          tool-preferences: u0
        })
        (ok true)
      )
      (ok true)
    ) ERR-SESSION-NOT-FOUND)
    
    (var-set total-recording-sessions session-id)
    (var-set active-recording-sessions (+ (var-get active-recording-sessions) u1))
    (ok session-id)
  )
)

;; Detect and process a gesture
(define-public (detect-gesture
    (gesture-type uint)
    (position-x int)
    (position-y int)
    (position-z int)
    (velocity-x int)
    (velocity-y int)
    (velocity-z int)
    (confidence uint)
  )
  (let (
    (session-data (unwrap! (map-get? recording-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (detection-id (+ (var-get total-gestures-detected) u1))
    (current-time stacks-block-height)
  )
    (asserts! (or (is-eq gesture-type GESTURE-TYPE-HAND)
                  (is-eq gesture-type GESTURE-TYPE-HEAD)
                  (is-eq gesture-type GESTURE-TYPE-BODY)
                  (is-eq gesture-type GESTURE-TYPE-EYE)) ERR-INVALID-GESTURE)
    (asserts! (and (>= confidence u0) (<= confidence u100)) ERR-INVALID-GESTURE-DATA)
    (asserts! (is-eq (get recording-state session-data) RECORDING-STATE-ACTIVE) ERR-INVALID-RECORDING)
    
    ;; Store gesture detection data
    (map-set gesture-detections detection-id {
      user: tx-sender,
      session-id: (get session-id session-data),
      gesture-type: gesture-type,
      position-data: (list position-x position-y position-z velocity-x velocity-y velocity-z),
      velocity-data: (list velocity-x velocity-y velocity-z),
      confidence-score: confidence,
      detection-time: current-time,
      pattern-match: u0,
      command-triggered: u0,
      processing-duration: u0
    })
    
    ;; Update session gesture count
    (map-set recording-sessions tx-sender (merge session-data {
      gesture-count: (+ (get gesture-count session-data) u1),
      last-gesture-time: current-time
    }))
    
    ;; Process gesture for command recognition
    (let (
      (command-result (try! (process-gesture-command gesture-type position-x position-y confidence)))
    )
      (var-set total-gestures-detected detection-id)
      (ok { detection-id: detection-id, command: command-result })
    )
  )
)

;; Process gesture and trigger appropriate command
(define-private (process-gesture-command (gesture-type uint) (pos-x int) (pos-y int) (confidence uint))
  (let (
    (session-data (unwrap! (map-get? recording-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (tools-data (unwrap! (map-get? practice-tools tx-sender) ERR-SESSION-NOT-FOUND))
  )
    (if (>= confidence (var-get gesture-sensitivity))
      (begin
        ;; Determine command based on gesture pattern
        (let (
          (command (if (and (is-eq gesture-type GESTURE-TYPE-HAND) (> pos-y 500))
            GESTURE-CMD-START-RECORDING
            (if (and (is-eq gesture-type GESTURE-TYPE-HAND) (< pos-y -500))
              GESTURE-CMD-STOP-RECORDING
              (if (and (is-eq gesture-type GESTURE-TYPE-HAND) (> pos-x 400))
                GESTURE-CMD-NEXT-PAGE
                (if (and (is-eq gesture-type GESTURE-TYPE-HAND) (< pos-x -400))
                  GESTURE-CMD-PREV-PAGE
                  (if (and (is-eq gesture-type GESTURE-TYPE-HEAD) (> pos-y 300))
                    GESTURE-CMD-ZOOM-IN
                    (if (and (is-eq gesture-type GESTURE-TYPE-HEAD) (< pos-y -300))
                      GESTURE-CMD-ZOOM-OUT
                      ;; Default
                      GESTURE-CMD-TOGGLE-METRONOME
                    )
                  )
                )
              )
            )
          ))
        )
          ;; Execute the command
          (try! (execute-gesture-command command))
          (ok command)
        )
      )
      (ok u0)
    )
  )
)

;; Execute a gesture command
(define-private (execute-gesture-command (command uint))
  (let (
    (session-data (unwrap! (map-get? recording-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (tools-data (unwrap! (map-get? practice-tools tx-sender) ERR-SESSION-NOT-FOUND))
  )
    ;; Execute the appropriate command
    (begin
      (if (is-eq command GESTURE-CMD-START-RECORDING)
        (map-set recording-sessions tx-sender (merge session-data {
          recording-state: RECORDING-STATE-ACTIVE
        }))
        (if (is-eq command GESTURE-CMD-STOP-RECORDING)
          (map-set recording-sessions tx-sender (merge session-data {
            recording-state: RECORDING-STATE-STOPPED
          }))
          (if (is-eq command GESTURE-CMD-PAUSE-RECORDING)
            (map-set recording-sessions tx-sender (merge session-data {
              recording-state: RECORDING-STATE-PAUSED,
              pause-time: stacks-block-height
            }))
            ;; Tool controls
            (if (is-eq command GESTURE-CMD-TOGGLE-METRONOME)
              (map-set practice-tools tx-sender (merge tools-data {
                metronome-active: (not (get metronome-active tools-data)),
                last-control-time: stacks-block-height
              }))
              (if (is-eq command GESTURE-CMD-INCREASE-TEMPO)
                (map-set practice-tools tx-sender (merge tools-data {
                  current-tempo: (if (< (+ (get current-tempo tools-data) u10) u200) (+ (get current-tempo tools-data) u10) u200),
                  last-control-time: stacks-block-height
                }))
                (if (is-eq command GESTURE-CMD-DECREASE-TEMPO)
                  (map-set practice-tools tx-sender (merge tools-data {
                    current-tempo: (if (> (- (get current-tempo tools-data) u10) u60) (- (get current-tempo tools-data) u10) u60),
                    last-control-time: stacks-block-height
                  }))
                  ;; Page navigation
                  (if (is-eq command GESTURE-CMD-NEXT-PAGE)
                    (map-set practice-tools tx-sender (merge tools-data {
                      page-number: (+ (get page-number tools-data) u1),
                      last-control-time: stacks-block-height
                    }))
                    (if (is-eq command GESTURE-CMD-PREV-PAGE)
                      (map-set practice-tools tx-sender (merge tools-data {
                        page-number: (if (> (- (get page-number tools-data) u1) u1) (- (get page-number tools-data) u1) u1),
                        last-control-time: stacks-block-height
                      }))
                      ;; Display controls
                      (if (is-eq command GESTURE-CMD-ZOOM-IN)
                        (map-set practice-tools tx-sender (merge tools-data {
                          zoom-level: (if (< (+ (get zoom-level tools-data) u25) u200) (+ (get zoom-level tools-data) u25) u200),
                          last-control-time: stacks-block-height
                        }))
                        (if (is-eq command GESTURE-CMD-ZOOM-OUT)
                          (map-set practice-tools tx-sender (merge tools-data {
                            zoom-level: (if (> (- (get zoom-level tools-data) u25) u50) (- (get zoom-level tools-data) u25) u50),
                            last-control-time: stacks-block-height
                          }))
                          ;; Default case
                          true
                        )
                      )
                    )
                  )
                )
              )
            )
          )
        )
      )
      ;; Update command execution count
      (map-set recording-sessions tx-sender (merge session-data {
        commands-executed: (+ (get commands-executed session-data) u1)
      }))
      
      (ok true)
    )
  )
)

;; Create custom gesture pattern
(define-public (create-gesture-pattern
    (gesture-type uint)
    (command uint)
    (pattern-data (list 10 int))
    (confidence-threshold uint)
    (duration-min uint)
    (duration-max uint)
  )
  (let (
    (pattern-id (+ (var-get total-gestures-detected) u1))
  )
    (asserts! (and (>= confidence-threshold u50) (<= confidence-threshold u100)) ERR-INVALID-GESTURE)
    (asserts! (< duration-min duration-max) ERR-INVALID-GESTURE)
    (asserts! (> (len pattern-data) u0) ERR-INVALID-GESTURE-DATA)
    
    (map-set gesture-patterns pattern-id {
      gesture-type: gesture-type,
      command: command,
      pattern-data: pattern-data,
      confidence-threshold: confidence-threshold,
      duration-min: duration-min,
      duration-max: duration-max,
      created-by: tx-sender,
      usage-count: u0,
      last-used: u0
    })
    
    (ok pattern-id)
  )
)

;; End recording session and generate analytics
(define-public (end-recording-session (quality-score uint))
  (let (
    (session-data (unwrap! (map-get? recording-sessions tx-sender) ERR-SESSION-NOT-FOUND))
    (session-id (get session-id session-data))
    (end-time stacks-block-height)
    (total-duration (- end-time (get start-time session-data)))
  )
    (asserts! (<= quality-score u100) ERR-INVALID-RECORDING)
    
    ;; Update session with final data
    (map-set recording-sessions tx-sender (merge session-data {
      recording-state: RECORDING-STATE-STOPPED,
      total-duration: total-duration,
      quality-score: quality-score
    }))
    
    ;; Calculate performance analytics
    (let (
      (gesture-count (get gesture-count session-data))
      (commands-executed (get commands-executed session-data))
      (success-rate (if (> gesture-count u0) (/ (* commands-executed u100) gesture-count) u0))
      (analytics-key { user: tx-sender, session-id: session-id })
    )
      (map-set performance-analytics analytics-key {
        total-gestures: gesture-count,
        successful-gestures: commands-executed,
        failed-gestures: (- gesture-count commands-executed),
        average-response-time: (if (> commands-executed u0) (/ total-duration commands-executed) u0),
        gesture-accuracy: success-rate,
        most-used-gesture: GESTURE-TYPE-HAND,
        session-efficiency: (if (< (/ (* success-rate quality-score) u100) u100) (/ (* success-rate quality-score) u100) u100),
        improvement-score: quality-score
      })
    )
    
    ;; Clean up session
    (var-set active-recording-sessions (- (var-get active-recording-sessions) u1))
    (map-delete recording-sessions tx-sender)
    
    (ok { session-id: session-id, duration: total-duration, quality: quality-score })
  )
)

;; Update gesture sensitivity settings
(define-public (update-gesture-sensitivity (new-sensitivity uint))
  (begin
    (asserts! (and (>= new-sensitivity u10) (<= new-sensitivity u100)) ERR-INVALID-GESTURE)
    (var-set gesture-sensitivity new-sensitivity)
    (ok true)
  )
)

;; Read-only functions

;; Get recording session info
(define-read-only (get-recording-session (user principal))
  (map-get? recording-sessions user)
)

;; Get gesture detection details
(define-read-only (get-gesture-detection (detection-id uint))
  (map-get? gesture-detections detection-id)
)

;; Get practice tool settings
(define-read-only (get-practice-tools (user principal))
  (map-get? practice-tools user)
)

;; Get user gesture profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-gesture-profiles user)
)

;; Get performance analytics
(define-read-only (get-performance-analytics (user principal) (session-id uint))
  (map-get? performance-analytics { user: user, session-id: session-id })
)

;; Get gesture pattern
(define-read-only (get-gesture-pattern (pattern-id uint))
  (map-get? gesture-patterns pattern-id)
)

;; Get controller statistics
(define-read-only (get-controller-stats)
  {
    total-gestures: (var-get total-gestures-detected),
    active-sessions: (var-get active-recording-sessions),
    total-sessions: (var-get total-recording-sessions),
    gesture-sensitivity: (var-get gesture-sensitivity),
    auto-recognition: (var-get auto-recognition-enabled)
  }
)

;; Check if user has active recording
(define-read-only (has-active-recording (user principal))
  (is-some (map-get? recording-sessions user))
)

;; Admin functions

;; Update global gesture settings (owner only)
(define-public (update-global-gesture-settings (sensitivity uint) (timeout uint) (auto-recognition bool))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR-UNAUTHORIZED)
    (asserts! (and (>= sensitivity u10) (<= sensitivity u100)) ERR-INVALID-GESTURE)
    (asserts! (and (>= timeout u10) (<= timeout u300)) ERR-INVALID-GESTURE)
    
    (var-set gesture-sensitivity sensitivity)
    (var-set gesture-timeout timeout)
    (var-set auto-recognition-enabled auto-recognition)
    (ok true)
  )
)
