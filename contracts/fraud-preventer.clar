;; Digital Advertising Fraud Prevention Contract
;; Prevents click fraud and impression manipulation in the advertising marketplace
;; Implements verification mechanisms and reputation management for fraud detection

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u400))
(define-constant ERR-IMPRESSION-NOT-FOUND (err u401))
(define-constant ERR-CLICK-NOT-FOUND (err u402))
(define-constant ERR-ALREADY-VERIFIED (err u403))
(define-constant ERR-INVALID-TIMESTAMP (err u404))
(define-constant ERR-SUSPICIOUS-ACTIVITY (err u405))
(define-constant ERR-USER-NOT-FOUND (err u406))
(define-constant ERR-FRAUD-REPORT-EXISTS (err u407))
(define-constant ERR-INVALID-REPUTATION (err u408))
(define-constant ERR-CAMPAIGN-NOT-FOUND (err u409))
(define-constant ERR-VERIFICATION-FAILED (err u410))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-REPUTATION u0)
(define-constant MAX-REPUTATION u10000)
(define-constant FRAUD-THRESHOLD u3) ;; Number of fraud reports to trigger investigation
(define-constant CLICK-VERIFICATION-WINDOW u6) ;; ~1 hour in blocks
(define-constant IMPRESSION-VERIFICATION-WINDOW u144) ;; ~24 hours in blocks
(define-constant SUSPICIOUS-CLICK-THRESHOLD u100) ;; Clicks per hour threshold
(define-constant BOT-DETECTION-SCORE u7500) ;; Score threshold for bot detection

;; Data Variables
(define-data-var total-impressions-verified uint u0)
(define-data-var total-clicks-verified uint u0)
(define-data-var total-fraud-reports uint u0)
(define-data-var impression-id-counter uint u0)
(define-data-var click-id-counter uint u0)
(define-data-var fraud-report-counter uint u0)

;; Data Maps

;; Impression verification records
(define-map impression-records
  { impression-id: uint }
  {
    campaign-id: uint,
    inventory-id: uint,
    user-agent-hash: (string-ascii 64),
    ip-hash: (string-ascii 64),
    timestamp: uint,
    verification-score: uint,
    is-verified: bool,
    is-bot: bool,
    verification-method: (string-ascii 30),
    verifier: (optional principal)
  }
)

;; Click verification records
(define-map click-records
  { click-id: uint }
  {
    impression-id: uint,
    campaign-id: uint,
    inventory-id: uint,
    click-timestamp: uint,
    user-agent-hash: (string-ascii 64),
    ip-hash: (string-ascii 64),
    verification-score: uint,
    is-verified: bool,
    is-fraudulent: bool,
    click-pattern-score: uint,
    verifier: (optional principal)
  }
)

;; User reputation tracking
(define-map user-reputation
  { user: principal }
  {
    reputation-score: uint,
    total-impressions: uint,
    total-clicks: uint,
    verified-impressions: uint,
    verified-clicks: uint,
    fraud-reports-filed: uint,
    fraud-reports-against: uint,
    last-activity: uint,
    account-status: (string-ascii 20)
  }
)

;; Fraud reports
(define-map fraud-reports
  { report-id: uint }
  {
    reporter: principal,
    reported-user: principal,
    report-type: (string-ascii 30),
    campaign-id: (optional uint),
    impression-id: (optional uint),
    click-id: (optional uint),
    description: (string-ascii 300),
    evidence-hash: (string-ascii 64),
    report-timestamp: uint,
    investigation-status: (string-ascii 20),
    resolution: (string-ascii 20),
    investigator: (optional principal)
  }
)

;; Bot detection patterns
(define-map bot-patterns
  { pattern-id: uint }
  {
    user-agent-hash: (string-ascii 64),
    ip-hash: (string-ascii 64),
    click-frequency: uint,
    pattern-score: uint,
    detection-timestamp: uint,
    pattern-type: (string-ascii 50),
    is-confirmed-bot: bool
  }
)

;; Bot pattern counter
(define-data-var bot-pattern-counter uint u0)

;; Suspicious activity tracking
(define-map suspicious-activity
  { activity-id: uint }
  {
    user-hash: (string-ascii 64),
    activity-type: (string-ascii 30),
    frequency: uint,
    time-window: uint,
    risk-score: uint,
    detected-at: uint,
    auto-flagged: bool
  }
)

;; Activity counter
(define-data-var activity-counter uint u0)

;; Fraud investigators (authorized personnel)
(define-map fraud-investigators
  { investigator: principal }
  { authorized: bool, authorized-by: principal }
)

;; Private Functions

;; Calculate verification score based on multiple factors
(define-private (calculate-verification-score 
  (user-agent-hash (string-ascii 64))
  (ip-hash (string-ascii 64))
  (timestamp uint)
  (user-reputation-score uint))
  (let ((time-score (if (< (- block-height timestamp) u6) u8000 u9000))
        (reputation-score (/ user-reputation-score u1))
        (pattern-score (if (is-known-bot-pattern user-agent-hash ip-hash) u2000 u9000)))
    (/ (+ time-score reputation-score pattern-score) u3)))

;; Check if pattern matches known bot signatures
(define-private (is-known-bot-pattern (user-agent-hash (string-ascii 64)) (ip-hash (string-ascii 64)))
  ;; In a real implementation, this would check against a database of known bot patterns
  false)

;; Detect click fraud patterns
(define-private (detect-click-fraud-pattern (click-frequency uint) (time-window uint))
  (> click-frequency SUSPICIOUS-CLICK-THRESHOLD))

;; Update user reputation score
(define-private (update-user-reputation (user principal) (score-change int) (activity-type (string-ascii 20)))
  (match (map-get? user-reputation { user: user })
    reputation
    (let ((current-score (get reputation-score reputation))
          (new-score (if (< score-change 0)
                       (if (> current-score (to-uint (- score-change))) (- current-score (to-uint (- score-change))) u0)
                       (if (< (+ current-score (to-uint score-change)) MAX-REPUTATION) (+ current-score (to-uint score-change)) MAX-REPUTATION))))
      
      (map-set user-reputation
        { user: user }
        (merge reputation {
          reputation-score: new-score,
          last-activity: block-height
        }))
      (ok new-score))
    ;; Initialize reputation if user doesn't exist
    (begin
      (map-set user-reputation
        { user: user }
        {
          reputation-score: u5000,
          total-impressions: u0,
          total-clicks: u0,
          verified-impressions: u0,
          verified-clicks: u0,
          fraud-reports-filed: u0,
          fraud-reports-against: u0,
          last-activity: block-height,
          account-status: "active"
        })
      (ok u5000))))

;; Check for suspicious activity patterns
(define-private (check-suspicious-activity (user-hash (string-ascii 64)) (activity-type (string-ascii 30)) (frequency uint))
  (let ((risk-score (if (> frequency u50) u8000 u3000)))
    (if (> risk-score u7000)
      (let ((new-activity-id (+ (var-get activity-counter) u1)))
        (var-set activity-counter new-activity-id)
        (map-set suspicious-activity
          { activity-id: new-activity-id }
          {
            user-hash: user-hash,
            activity-type: activity-type,
            frequency: frequency,
            time-window: u144,
            risk-score: risk-score,
            detected-at: block-height,
            auto-flagged: true
          })
        true)
      false)))

;; Public Functions

;; Verify impression authenticity
(define-public (verify-impression
  (campaign-id uint)
  (inventory-id uint)
  (user-agent-hash (string-ascii 64))
  (ip-hash (string-ascii 64))
  (timestamp uint))
  (begin
    (asserts! (<= timestamp block-height) ERR-INVALID-TIMESTAMP)
    (asserts! (>= timestamp (- block-height IMPRESSION-VERIFICATION-WINDOW)) ERR-INVALID-TIMESTAMP)
    
    (let ((new-impression-id (+ (var-get impression-id-counter) u1))
          (user-rep-score (default-to u5000 (get reputation-score (map-get? user-reputation { user: tx-sender }))))
          (verification-score (calculate-verification-score user-agent-hash ip-hash timestamp user-rep-score))
          (is-bot (< verification-score BOT-DETECTION-SCORE)))
      
      (var-set impression-id-counter new-impression-id)
      
      (map-set impression-records
        { impression-id: new-impression-id }
        {
          campaign-id: campaign-id,
          inventory-id: inventory-id,
          user-agent-hash: user-agent-hash,
          ip-hash: ip-hash,
          timestamp: timestamp,
          verification-score: verification-score,
          is-verified: (>= verification-score u7000),
          is-bot: is-bot,
          verification-method: "automated",
          verifier: (some tx-sender)
        })
      
      ;; Update user reputation based on verification
      (if (>= verification-score u7000)
        (unwrap-panic (update-user-reputation tx-sender 10 "impression"))
        (unwrap-panic (update-user-reputation tx-sender -50 "impression")))
      
      ;; Update statistics
      (var-set total-impressions-verified (+ (var-get total-impressions-verified) u1))
      
      (ok {
        impression-id: new-impression-id,
        is-verified: (>= verification-score u7000),
        is-bot: is-bot,
        verification-score: verification-score
      }))))

;; Verify click authenticity
(define-public (verify-click
  (impression-id uint)
  (campaign-id uint)
  (inventory-id uint)
  (user-agent-hash (string-ascii 64))
  (ip-hash (string-ascii 64))
  (click-timestamp uint))
  (begin
    (asserts! (<= click-timestamp block-height) ERR-INVALID-TIMESTAMP)
    (asserts! (>= click-timestamp (- block-height CLICK-VERIFICATION-WINDOW)) ERR-INVALID-TIMESTAMP)
    (asserts! (is-some (map-get? impression-records { impression-id: impression-id })) ERR-IMPRESSION-NOT-FOUND)
    
    (let ((new-click-id (+ (var-get click-id-counter) u1))
          (user-rep-score (default-to u5000 (get reputation-score (map-get? user-reputation { user: tx-sender }))))
          (verification-score (calculate-verification-score user-agent-hash ip-hash click-timestamp user-rep-score))
          (click-pattern-score u8000) ;; Simplified pattern analysis
          (is-fraudulent (or (< verification-score u6000) (< click-pattern-score u5000))))
      
      (var-set click-id-counter new-click-id)
      
      (map-set click-records
        { click-id: new-click-id }
        {
          impression-id: impression-id,
          campaign-id: campaign-id,
          inventory-id: inventory-id,
          click-timestamp: click-timestamp,
          user-agent-hash: user-agent-hash,
          ip-hash: ip-hash,
          verification-score: verification-score,
          is-verified: (not is-fraudulent),
          is-fraudulent: is-fraudulent,
          click-pattern-score: click-pattern-score,
          verifier: (some tx-sender)
        })
      
      ;; Update user reputation
      (if (not is-fraudulent)
        (unwrap-panic (update-user-reputation tx-sender 20 "click"))
        (unwrap-panic (update-user-reputation tx-sender -100 "click")))
      
      ;; Check for suspicious activity
      (check-suspicious-activity ip-hash "click" u1)
      
      ;; Update statistics
      (var-set total-clicks-verified (+ (var-get total-clicks-verified) u1))
      
      (ok {
        click-id: new-click-id,
        is-verified: (not is-fraudulent),
        is-fraudulent: is-fraudulent,
        verification-score: verification-score
      }))))

;; Report fraudulent activity
(define-public (report-fraud
  (reported-user principal)
  (report-type (string-ascii 30))
  (campaign-id (optional uint))
  (impression-id (optional uint))
  (click-id (optional uint))
  (description (string-ascii 300))
  (evidence-hash (string-ascii 64)))
  (let ((new-report-id (+ (var-get fraud-report-counter) u1)))
    (var-set fraud-report-counter new-report-id)
    
    (map-set fraud-reports
      { report-id: new-report-id }
      {
        reporter: tx-sender,
        reported-user: reported-user,
        report-type: report-type,
        campaign-id: campaign-id,
        impression-id: impression-id,
        click-id: click-id,
        description: description,
        evidence-hash: evidence-hash,
        report-timestamp: block-height,
        investigation-status: "pending",
        resolution: "unresolved",
        investigator: none
      })
    
    ;; Update reporter reputation (positive for reporting)
    (unwrap-panic (update-user-reputation tx-sender 50 "fraud-report"))
    
    ;; Update reported user reputation (negative)
    (unwrap-panic (update-user-reputation reported-user -200 "reported"))
    
    (var-set total-fraud-reports (+ (var-get total-fraud-reports) u1))
    (ok new-report-id)))

;; Update user reputation (authorized function)
(define-public (update-reputation (user principal) (new-reputation uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (get authorized (map-get? fraud-investigators { investigator: tx-sender }))))
              ERR-UNAUTHORIZED)
    (asserts! (and (>= new-reputation MIN-REPUTATION) (<= new-reputation MAX-REPUTATION)) ERR-INVALID-REPUTATION)
    
    (match (map-get? user-reputation { user: user })
      reputation
      (begin
        (map-set user-reputation
          { user: user }
          (merge reputation {
            reputation-score: new-reputation
          }))
        (ok true))
      ERR-USER-NOT-FOUND)))

;; Investigate fraud report
(define-public (investigate-fraud-report (report-id uint) (resolution (string-ascii 20)))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (get authorized (map-get? fraud-investigators { investigator: tx-sender }))))
              ERR-UNAUTHORIZED)
    
    (match (map-get? fraud-reports { report-id: report-id })
      report
      (begin
        (map-set fraud-reports
          { report-id: report-id }
          (merge report {
            investigation-status: "completed",
            resolution: resolution,
            investigator: (some tx-sender)
          }))
        
        ;; Apply consequences based on resolution
        (if (is-eq resolution "fraud-confirmed")
          (unwrap-panic (update-user-reputation (get reported-user report) -500 "fraud-confirmed"))
          (unwrap-panic (update-user-reputation (get reported-user report) 100 "fraud-dismissed")))
        
        (ok true))
      ERR-USER-NOT-FOUND)))

;; Add bot detection pattern
(define-public (add-bot-pattern
  (user-agent-hash (string-ascii 64))
  (ip-hash (string-ascii 64))
  (click-frequency uint)
  (pattern-type (string-ascii 50)))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (get authorized (map-get? fraud-investigators { investigator: tx-sender }))))
              ERR-UNAUTHORIZED)
    
    (let ((new-pattern-id (+ (var-get bot-pattern-counter) u1))
          (pattern-score (if (> click-frequency u200) u9000 u7000)))
      
      (var-set bot-pattern-counter new-pattern-id)
      
      (map-set bot-patterns
        { pattern-id: new-pattern-id }
        {
          user-agent-hash: user-agent-hash,
          ip-hash: ip-hash,
          click-frequency: click-frequency,
          pattern-score: pattern-score,
          detection-timestamp: block-height,
          pattern-type: pattern-type,
          is-confirmed-bot: (> pattern-score u8500)
        })
      
      (ok new-pattern-id))))

;; Authorize fraud investigator
(define-public (authorize-investigator (investigator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set fraud-investigators
      { investigator: investigator }
      { authorized: true, authorized-by: tx-sender })
    (ok true)))

;; Read-only functions

;; Get impression verification details
(define-read-only (get-impression-record (impression-id uint))
  (map-get? impression-records { impression-id: impression-id }))

;; Get click verification details
(define-read-only (get-click-record (click-id uint))
  (map-get? click-records { click-id: click-id }))

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
  (map-get? user-reputation { user: user }))

;; Get fraud report details
(define-read-only (get-fraud-report (report-id uint))
  (map-get? fraud-reports { report-id: report-id }))

;; Get bot pattern information
(define-read-only (get-bot-pattern (pattern-id uint))
  (map-get? bot-patterns { pattern-id: pattern-id }))

;; Get suspicious activity record
(define-read-only (get-suspicious-activity (activity-id uint))
  (map-get? suspicious-activity { activity-id: activity-id }))

;; Get fraud prevention statistics
(define-read-only (get-fraud-stats)
  {
    total-impressions-verified: (var-get total-impressions-verified),
    total-clicks-verified: (var-get total-clicks-verified),
    total-fraud-reports: (var-get total-fraud-reports),
    total-bot-patterns: (var-get bot-pattern-counter),
    suspicious-activities: (var-get activity-counter)
  })

;; Check if user is authorized investigator
(define-read-only (is-authorized-investigator (investigator principal))
  (default-to false (get authorized (map-get? fraud-investigators { investigator: investigator }))))
