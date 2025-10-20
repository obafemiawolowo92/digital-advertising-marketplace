;; Digital Advertising Inventory Manager Contract
;; Manages advertising inventory from publishers with bidding and allocation mechanisms
;; Handles ad space registration, pricing, and advertiser-publisher matching

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u300))
(define-constant ERR-PUBLISHER-EXISTS (err u301))
(define-constant ERR-PUBLISHER-NOT-FOUND (err u302))
(define-constant ERR-INVENTORY-NOT-FOUND (err u303))
(define-constant ERR-INVALID-PRICE (err u304))
(define-constant ERR-INVALID-DIMENSIONS (err u305))
(define-constant ERR-INVENTORY-UNAVAILABLE (err u306))
(define-constant ERR-BID-TOO-LOW (err u307))
(define-constant ERR-ADVERTISER-NOT-FOUND (err u308))
(define-constant ERR-INSUFFICIENT-BALANCE (err u309))
(define-constant ERR-BID-NOT-FOUND (err u310))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-PRICE u100) ;; Minimum price in microSTX
(define-constant MAX-PRICE u1000000000) ;; Maximum price in microSTX
(define-constant MIN-DIMENSION u10) ;; Minimum ad dimension in pixels
(define-constant MAX-DIMENSION u2000) ;; Maximum ad dimension in pixels
(define-constant BID-VALIDITY-PERIOD u144) ;; ~24 hours in blocks

;; Data Variables
(define-data-var total-publishers uint u0)
(define-data-var total-inventory uint u0)
(define-data-var total-bids uint u0)
(define-data-var publisher-id-counter uint u0)
(define-data-var inventory-id-counter uint u0)
(define-data-var bid-id-counter uint u0)

;; Data Maps

;; Publisher registry and information
(define-map publishers
  { publisher-id: uint }
  {
    publisher-name: (string-ascii 100),
    website-url: (string-ascii 200),
    contact-email: (string-ascii 100),
    owner: principal,
    reputation-score: uint,
    total-inventory-slots: uint,
    active-campaigns: uint,
    total-revenue: uint,
    registration-date: uint,
    verification-status: (string-ascii 20),
    category: (string-ascii 50)
  }
)

;; Publisher name to ID mapping
(define-map publisher-name-to-id
  { publisher-name: (string-ascii 100) }
  { publisher-id: uint }
)

;; Advertising inventory slots
(define-map advertising-inventory
  { inventory-id: uint }
  {
    publisher-id: uint,
    slot-name: (string-ascii 100),
    ad-format: (string-ascii 30),
    width: uint,
    height: uint,
    position: (string-ascii 50),
    category: (string-ascii 50),
    base-price: uint,
    current-price: uint,
    availability-start: uint,
    availability-end: uint,
    is-available: bool,
    impressions-estimate: uint,
    click-rate-estimate: uint,
    created-at: uint
  }
)

;; Advertiser registry
(define-map advertisers
  { advertiser-id: uint }
  {
    advertiser-name: (string-ascii 100),
    company-name: (string-ascii 100),
    contact-email: (string-ascii 100),
    owner: principal,
    account-balance: uint,
    total-spent: uint,
    active-bids: uint,
    reputation-score: uint,
    registration-date: uint,
    verification-status: (string-ascii 20)
  }
)

;; Advertiser counter
(define-data-var advertiser-id-counter uint u0)

;; Bidding system
(define-map bids
  { bid-id: uint }
  {
    inventory-id: uint,
    advertiser-id: uint,
    bid-amount: uint,
    campaign-duration: uint,
    target-impressions: uint,
    ad-creative-hash: (string-ascii 64),
    bid-timestamp: uint,
    bid-expiry: uint,
    status: (string-ascii 20),
    accepted-at: (optional uint)
  }
)

;; Active campaigns
(define-map active-campaigns
  { campaign-id: uint }
  {
    inventory-id: uint,
    advertiser-id: uint,
    bid-id: uint,
    start-date: uint,
    end-date: uint,
    total-cost: uint,
    impressions-delivered: uint,
    clicks-delivered: uint,
    campaign-status: (string-ascii 20)
  }
)

;; Campaign counter
(define-data-var campaign-id-counter uint u0)

;; Inventory performance metrics
(define-map inventory-metrics
  { inventory-id: uint }
  {
    total-impressions: uint,
    total-clicks: uint,
    total-revenue: uint,
    average-ctr: uint,
    campaigns-completed: uint,
    last-updated: uint
  }
)

;; Platform managers (authorized personnel)
(define-map platform-managers
  { manager: principal }
  { authorized: bool, authorized-by: principal }
)

;; Private Functions

;; Calculate dynamic pricing based on demand and performance
(define-private (calculate-dynamic-price (base-price uint) (impressions-estimate uint) (click-rate uint))
  (let ((demand-multiplier (if (> impressions-estimate u100000) u120 u100))
        (performance-multiplier (if (> click-rate u200) u110 u100)))
    (/ (* base-price demand-multiplier performance-multiplier) u10000)))

;; Validate inventory slot parameters
(define-private (validate-inventory-params (width uint) (height uint) (price uint))
  (and (>= width MIN-DIMENSION)
       (<= width MAX-DIMENSION)
       (>= height MIN-DIMENSION)
       (<= height MAX-DIMENSION)
       (>= price MIN-PRICE)
       (<= price MAX-PRICE)))

;; Check if bid is competitive
(define-private (is-competitive-bid (inventory-id uint) (bid-amount uint))
  (match (map-get? advertising-inventory { inventory-id: inventory-id })
    inventory
    (>= bid-amount (get current-price inventory))
    false))

;; Update publisher statistics
(define-private (update-publisher-stats (publisher-id uint) (revenue uint))
  (match (map-get? publishers { publisher-id: publisher-id })
    publisher
    (begin
      (map-set publishers
        { publisher-id: publisher-id }
        (merge publisher {
          total-revenue: (+ (get total-revenue publisher) revenue)
        }))
      (ok true))
    (ok false)))

;; Public Functions

;; Register a new publisher
(define-public (register-publisher 
  (publisher-name (string-ascii 100))
  (website-url (string-ascii 200))
  (contact-email (string-ascii 100))
  (category (string-ascii 50)))
  (begin
    (asserts! (is-none (map-get? publisher-name-to-id { publisher-name: publisher-name })) ERR-PUBLISHER-EXISTS)
    
    (let ((new-publisher-id (+ (var-get publisher-id-counter) u1)))
      (var-set publisher-id-counter new-publisher-id)
      
      (map-set publishers
        { publisher-id: new-publisher-id }
        {
          publisher-name: publisher-name,
          website-url: website-url,
          contact-email: contact-email,
          owner: tx-sender,
          reputation-score: u5000, ;; Start with neutral score
          total-inventory-slots: u0,
          active-campaigns: u0,
          total-revenue: u0,
          registration-date: block-height,
          verification-status: "pending",
          category: category
        })
      
      (map-set publisher-name-to-id
        { publisher-name: publisher-name }
        { publisher-id: new-publisher-id })
      
      (var-set total-publishers (+ (var-get total-publishers) u1))
      (ok new-publisher-id))))

;; Register a new advertiser
(define-public (register-advertiser
  (advertiser-name (string-ascii 100))
  (company-name (string-ascii 100))
  (contact-email (string-ascii 100)))
  (let ((new-advertiser-id (+ (var-get advertiser-id-counter) u1)))
    (var-set advertiser-id-counter new-advertiser-id)
    
    (map-set advertisers
      { advertiser-id: new-advertiser-id }
      {
        advertiser-name: advertiser-name,
        company-name: company-name,
        contact-email: contact-email,
        owner: tx-sender,
        account-balance: u0,
        total-spent: u0,
        active-bids: u0,
        reputation-score: u5000,
        registration-date: block-height,
        verification-status: "pending"
      })
    
    (ok new-advertiser-id)))

;; Add advertising inventory
(define-public (add-inventory
  (publisher-id uint)
  (slot-name (string-ascii 100))
  (ad-format (string-ascii 30))
  (width uint)
  (height uint)
  (position (string-ascii 50))
  (category (string-ascii 50))
  (base-price uint)
  (availability-duration uint)
  (impressions-estimate uint)
  (click-rate-estimate uint))
  (begin
    (asserts! (validate-inventory-params width height base-price) ERR-INVALID-DIMENSIONS)
    
    (match (map-get? publishers { publisher-id: publisher-id })
      publisher
      (begin
        (asserts! (is-eq tx-sender (get owner publisher)) ERR-UNAUTHORIZED)
        
        (let ((new-inventory-id (+ (var-get inventory-id-counter) u1))
              (dynamic-price (calculate-dynamic-price base-price impressions-estimate click-rate-estimate)))
          
          (var-set inventory-id-counter new-inventory-id)
          
          (map-set advertising-inventory
            { inventory-id: new-inventory-id }
            {
              publisher-id: publisher-id,
              slot-name: slot-name,
              ad-format: ad-format,
              width: width,
              height: height,
              position: position,
              category: category,
              base-price: base-price,
              current-price: dynamic-price,
              availability-start: block-height,
              availability-end: (+ block-height availability-duration),
              is-available: true,
              impressions-estimate: impressions-estimate,
              click-rate-estimate: click-rate-estimate,
              created-at: block-height
            })
          
          ;; Initialize metrics
          (map-set inventory-metrics
            { inventory-id: new-inventory-id }
            {
              total-impressions: u0,
              total-clicks: u0,
              total-revenue: u0,
              average-ctr: u0,
              campaigns-completed: u0,
              last-updated: block-height
            })
          
          ;; Update publisher stats
          (map-set publishers
            { publisher-id: publisher-id }
            (merge publisher {
              total-inventory-slots: (+ (get total-inventory-slots publisher) u1)
            }))
          
          (var-set total-inventory (+ (var-get total-inventory) u1))
          (ok new-inventory-id)))
      ERR-PUBLISHER-NOT-FOUND)))

;; Place bid on inventory
(define-public (place-bid
  (advertiser-id uint)
  (inventory-id uint)
  (bid-amount uint)
  (campaign-duration uint)
  (target-impressions uint)
  (ad-creative-hash (string-ascii 64)))
  (begin
    (asserts! (is-some (map-get? advertisers { advertiser-id: advertiser-id })) ERR-ADVERTISER-NOT-FOUND)
    (asserts! (is-some (map-get? advertising-inventory { inventory-id: inventory-id })) ERR-INVENTORY-NOT-FOUND)
    
    (match (map-get? advertisers { advertiser-id: advertiser-id })
      advertiser
      (begin
        (asserts! (is-eq tx-sender (get owner advertiser)) ERR-UNAUTHORIZED)
        (asserts! (>= (get account-balance advertiser) bid-amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (is-competitive-bid inventory-id bid-amount) ERR-BID-TOO-LOW)
        
        (let ((new-bid-id (+ (var-get bid-id-counter) u1)))
          (var-set bid-id-counter new-bid-id)
          
          (map-set bids
            { bid-id: new-bid-id }
            {
              inventory-id: inventory-id,
              advertiser-id: advertiser-id,
              bid-amount: bid-amount,
              campaign-duration: campaign-duration,
              target-impressions: target-impressions,
              ad-creative-hash: ad-creative-hash,
              bid-timestamp: block-height,
              bid-expiry: (+ block-height BID-VALIDITY-PERIOD),
              status: "pending",
              accepted-at: none
            })
          
          ;; Update advertiser stats
          (map-set advertisers
            { advertiser-id: advertiser-id }
            (merge advertiser {
              active-bids: (+ (get active-bids advertiser) u1)
            }))
          
          (var-set total-bids (+ (var-get total-bids) u1))
          (ok new-bid-id)))
      ERR-ADVERTISER-NOT-FOUND)))

;; Accept bid (by publisher)
(define-public (accept-bid (bid-id uint))
  (match (map-get? bids { bid-id: bid-id })
    bid
    (match (map-get? advertising-inventory { inventory-id: (get inventory-id bid) })
      inventory
      (match (map-get? publishers { publisher-id: (get publisher-id inventory) })
        publisher
        (begin
          (asserts! (is-eq tx-sender (get owner publisher)) ERR-UNAUTHORIZED)
          (asserts! (get is-available inventory) ERR-INVENTORY-UNAVAILABLE)
          (asserts! (< block-height (get bid-expiry bid)) ERR-BID-NOT-FOUND)
          
          ;; Create active campaign
          (let ((new-campaign-id (+ (var-get campaign-id-counter) u1)))
            (var-set campaign-id-counter new-campaign-id)
            
            (map-set active-campaigns
              { campaign-id: new-campaign-id }
              {
                inventory-id: (get inventory-id bid),
                advertiser-id: (get advertiser-id bid),
                bid-id: bid-id,
                start-date: block-height,
                end-date: (+ block-height (get campaign-duration bid)),
                total-cost: (get bid-amount bid),
                impressions-delivered: u0,
                clicks-delivered: u0,
                campaign-status: "active"
              })
            
            ;; Update bid status
            (map-set bids
              { bid-id: bid-id }
              (merge bid {
                status: "accepted",
                accepted-at: (some block-height)
              }))
            
            ;; Mark inventory as unavailable
            (map-set advertising-inventory
              { inventory-id: (get inventory-id bid) }
              (merge inventory {
                is-available: false
              }))
            
            ;; Update publisher stats
            (unwrap-panic (update-publisher-stats (get publisher-id inventory) (get bid-amount bid)))
            
            (ok new-campaign-id)))
        ERR-PUBLISHER-NOT-FOUND)
      ERR-INVENTORY-NOT-FOUND)
    ERR-BID-NOT-FOUND))

;; Update inventory pricing
(define-public (update-inventory-pricing (inventory-id uint) (new-price uint))
  (match (map-get? advertising-inventory { inventory-id: inventory-id })
    inventory
    (match (map-get? publishers { publisher-id: (get publisher-id inventory) })
      publisher
      (begin
        (asserts! (is-eq tx-sender (get owner publisher)) ERR-UNAUTHORIZED)
        (asserts! (and (>= new-price MIN-PRICE) (<= new-price MAX-PRICE)) ERR-INVALID-PRICE)
        
        (map-set advertising-inventory
          { inventory-id: inventory-id }
          (merge inventory {
            current-price: new-price
          }))
        
        (ok true))
      ERR-PUBLISHER-NOT-FOUND)
    ERR-INVENTORY-NOT-FOUND))

;; Deposit funds to advertiser account
(define-public (deposit-funds (advertiser-id uint) (amount uint))
  (match (map-get? advertisers { advertiser-id: advertiser-id })
    advertiser
    (begin
      (asserts! (is-eq tx-sender (get owner advertiser)) ERR-UNAUTHORIZED)
      
      ;; In a real implementation, this would handle STX transfer
      (map-set advertisers
        { advertiser-id: advertiser-id }
        (merge advertiser {
          account-balance: (+ (get account-balance advertiser) amount)
        }))
      
      (ok true))
    ERR-ADVERTISER-NOT-FOUND))

;; Verify publisher (platform manager function)
(define-public (verify-publisher (publisher-id uint))
  (begin
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (default-to false (get authorized (map-get? platform-managers { manager: tx-sender }))))
              ERR-UNAUTHORIZED)
    
    (match (map-get? publishers { publisher-id: publisher-id })
      publisher
      (begin
        (map-set publishers
          { publisher-id: publisher-id }
          (merge publisher {
            verification-status: "verified",
            reputation-score: u7500
          }))
        (ok true))
      ERR-PUBLISHER-NOT-FOUND)))

;; Authorize platform manager
(define-public (authorize-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (map-set platform-managers
      { manager: manager }
      { authorized: true, authorized-by: tx-sender })
    (ok true)))

;; Read-only functions

;; Get publisher information
(define-read-only (get-publisher (publisher-id uint))
  (map-get? publishers { publisher-id: publisher-id }))

;; Get advertiser information
(define-read-only (get-advertiser (advertiser-id uint))
  (map-get? advertisers { advertiser-id: advertiser-id }))

;; Get inventory information
(define-read-only (get-inventory (inventory-id uint))
  (map-get? advertising-inventory { inventory-id: inventory-id }))

;; Get bid information
(define-read-only (get-bid (bid-id uint))
  (map-get? bids { bid-id: bid-id }))

;; Get campaign information
(define-read-only (get-campaign (campaign-id uint))
  (map-get? active-campaigns { campaign-id: campaign-id }))

;; Get inventory metrics
(define-read-only (get-inventory-metrics (inventory-id uint))
  (map-get? inventory-metrics { inventory-id: inventory-id }))

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-publishers: (var-get total-publishers),
    total-inventory: (var-get total-inventory),
    total-bids: (var-get total-bids),
    total-advertisers: (var-get advertiser-id-counter),
    active-campaigns: (var-get campaign-id-counter)
  })

;; Check if user is authorized manager
(define-read-only (is-authorized-manager (manager principal))
  (default-to false (get authorized (map-get? platform-managers { manager: manager }))))
