// Payment gateway port. The SQL side never names a gateway (`payment_intents
// .gateway` is data); the Edge Functions talk to this interface only, so a
// second provider is an adapter, not a migration.

export type GatewayStatus =
  | 'APPROVED'
  | 'DECLINED'
  | 'VOIDED'
  | 'ERROR'
  | 'PENDING'

export type GatewayEvent = {
  transactionId: string
  reference: string
  status: GatewayStatus
  /** Amount in the lot currency's major unit (COP pesos, USD cents). */
  amount: number
  currency: string
  method: string
  occurredAt: string
  raw: unknown
}

export type VerifiedEvent = GatewayEvent & {
  /**
   * `true`: the signature proves the transaction by itself. `false`: the event
   * is only a hint; apply what `findTransaction` answers, never the event.
   */
  trusted: boolean
}

export type CheckoutRequest = {
  reference: string
  amount: number
  currency: string
  redirectUrl: string
  expiresAt: string
}

export type CheckoutSession = { checkoutUrl: string }

export interface PaymentGateway {
  readonly name: string
  isConfigured(): boolean
  createCheckout(input: CheckoutRequest): Promise<CheckoutSession>
  /** `null` means the signature did not verify (never trust the body). */
  verifyEvent(rawBody: string, headers: Headers): Promise<VerifiedEvent | null>
  /** `null` = the gateway does not know it. Throws when it cannot answer. */
  findTransaction(transactionId: string): Promise<GatewayEvent | null>
  /** Every attempt with that reference. Throws when the gateway cannot answer. */
  findByReference(reference: string): Promise<GatewayEvent[]>
}
