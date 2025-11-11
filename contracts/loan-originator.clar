;; loan-originator
;; Tokenized Real Estate Loans - Mortgage origination and fractional lending

;; Constants and errors
(define-constant err-unauthorized (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-invalid-rate (err u103))
(define-constant err-already-approved (err u104))
(define-constant err-not-approved (err u105))
(define-constant err-overfund (err u106))
(define-constant err-underfund (err u107))
(define-constant err-payment-too-low (err u108))
(define-constant err-defaulted (err u109))
(define-constant err-not-defaulted (err u110))

(define-data-var loan-id-nonce uint u0)
(define-data-var payment-seq-nonce uint u0)

;; Loan status
(define-constant status-applied u1)
(define-constant status-approved u2)
(define-constant status-funded u3)
(define-constant status-active u4)
(define-constant status-defaulted u5)
(define-constant status-foreclosed u6)
(define-constant status-closed u7)

;; Loan data
(define-map loans
  { loan-id: uint }
  {
    borrower: principal,
    property-hash: (buff 32),
    principal-amount: uint,
    funded-amount: uint,
    interest-rate-bps: uint,
    term-days: uint,
    start-date: (optional uint),
    next-due-date: (optional uint),
    status: uint,
    total-paid: uint,
    created-at: uint
  }
)

;; Lender contributions per loan
(define-map contributions
  { loan-id: uint, lender: principal }
  { amount: uint }
)

;; Payment history
(define-map payments
  { loan-id: uint, seq: uint }
  { amount: uint, paid-at: uint }
)

;; Private helpers
(define-private (days (n uint)) (* n u86400))

(define-private (require-approved (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get status loan) status-approved) err-not-approved)
    (ok loan)
  )
)

(define-private (require-active (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get status loan) status-active) err-unauthorized)
    (ok loan)
  )
)

;; Public: apply for loan
(define-public (apply-loan
  (property-hash (buff 32))
  (principal-amount uint)
  (interest-rate-bps uint)
  (term-days uint))
  (begin
    (asserts! (> principal-amount u0) err-invalid-amount)
    (asserts! (and (> interest-rate-bps u0) (<= interest-rate-bps u5000)) err-invalid-rate)
    (asserts! (> term-days u0) err-invalid-amount)
    (let ((loan-id (+ (var-get loan-id-nonce) u1)))
      (map-set loans { loan-id: loan-id }
        {
          borrower: tx-sender,
          property-hash: property-hash,
          principal-amount: principal-amount,
          funded-amount: u0,
          interest-rate-bps: interest-rate-bps,
          term-days: term-days,
          start-date: none,
          next-due-date: none,
          status: status-applied,
          total-paid: u0,
          created-at: stacks-block-height
        }
      )
      (var-set loan-id-nonce loan-id)
      (ok loan-id)
    )
  )
)

;; Public: approve loan (borrower self-approval for simplicity)
(define-public (approve-loan (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get borrower loan) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status loan) status-applied) err-unauthorized)
    (map-set loans { loan-id: loan-id } (merge loan { status: status-approved }))
    (ok true)
  )
)

;; Public: contribute funding
(define-public (fund-loan (loan-id uint) (amount uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (is-eq (get status loan) status-approved) err-not-approved)
    (let (
      (new-funded (+ (get funded-amount loan) amount))
    )
      (asserts! (<= new-funded (get principal-amount loan)) err-overfund)
      (map-set contributions { loan-id: loan-id, lender: tx-sender }
        (match (map-get? contributions { loan-id: loan-id, lender: tx-sender })
          existing { amount: (+ (get amount existing) amount) }
          { amount: amount }
        )
      )
      (map-set loans { loan-id: loan-id } (merge loan { funded-amount: new-funded }))
      (if (is-eq new-funded (get principal-amount loan))
        (begin
          (map-set loans { loan-id: loan-id }
            (merge loan {
              funded-amount: new-funded,
              status: status-active,
              start-date: (some stacks-block-height),
              next-due-date: (some (+ stacks-block-height (days u30)))
            })
          )
          (ok true)
        )
        (ok true)
      )
    )
  )
)

;; Public: make a payment
(define-public (make-payment (loan-id uint) (amount uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get borrower loan) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status loan) status-active) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    (let (
      (seq (+ (var-get payment-seq-nonce) u1))
      (new-total (+ (get total-paid loan) amount))
    )
      (var-set payment-seq-nonce seq)
      (map-set payments { loan-id: loan-id, seq: seq } { amount: amount, paid-at: stacks-block-height })
      (map-set loans { loan-id: loan-id } (merge loan { total-paid: new-total }))
      (ok true)
    )
  )
)

;; Public: declare default (anyone can trigger if overdue)
(define-public (declare-default (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get status loan) status-active) err-unauthorized)
    (let ((due (unwrap! (get next-due-date loan) err-unauthorized)))
      (if (> stacks-block-height due)
        (begin
          (map-set loans { loan-id: loan-id } (merge loan { status: status-defaulted }))
          (ok true)
        )
        err-unauthorized
      )
    )
  )
)

;; Public: foreclose defaulted loan
(define-public (foreclose (loan-id uint))
  (let ((loan (unwrap! (map-get? loans { loan-id: loan-id }) err-not-found)))
    (asserts! (is-eq (get status loan) status-defaulted) err-not-defaulted)
    (map-set loans { loan-id: loan-id } (merge loan { status: status-foreclosed }))
    (ok true)
  )
)

;; Read-only views
(define-read-only (get-loan (loan-id uint))
  (ok (map-get? loans { loan-id: loan-id }))
)

(define-read-only (get-contribution (loan-id uint) (lender principal))
  (ok (map-get? contributions { loan-id: loan-id, lender: lender }))
)

(define-read-only (get-payment (loan-id uint) (seq uint))
  (ok (map-get? payments { loan-id: loan-id, seq: seq }))
)

