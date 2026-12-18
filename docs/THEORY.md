# Mathematical Foundations — `ocaml-market-maker`

---

## 1. Market Microstructure & Inventory Setup
Consider a market maker quoting limit sell (ask) and limit buy (bid) prices around a mid-price process $S_t$ over a finite trading horizon $[0, T]$, with time-to-maturity $\tau = T - t \ge 0$:
- **Mid-price dynamics:** Under the baseline Avellaneda–Stoikov (AS) model, $S_t$ follows an arithmetic Brownian motion:
  $$dS_t = \sigma \, dW_t, \qquad S_0 = s_0, \quad \sigma > 0.$$
- **Inventory process:** Let $q_t \in \{-Q, \dots, +Q\}$ denote signed inventory on a bounded grid of maximum capacity $Q \in \mathbb{N}$, updated by $+1$ on bid fills ($N_t^b$) and $-1$ on ask fills ($N_t^a$):
  $$q_t = q_0 + N_t^b - N_t^a.$$
- **Quote offsets & arrival intensities:** For bid distance $\delta_t^b \ge 0$ below $S_t$ and ask distance $\delta_t^a \ge 0$ above $S_t$, exponential fill intensities are modeled as:
  $$\lambda^b(\delta^b) = A e^{-\kappa \delta^b}, \qquad \lambda^a(\delta^a) = A e^{-\kappa \delta^a}, \qquad A > 0,\ \kappa > 0.$$

---
---

## 2. Avellaneda–Stoikov (AS) Optimal Quoting (2008)

### 2.1 Reservation Price & Optimal Spread
With constant absolute risk aversion (CARA) parameter $\gamma > 0$, volatility $\sigma > 0$, liquidity parameter $\kappa > 0$, and time-to-horizon $\tau = T - t \ge 0$, the AS asymptotic approximations are:
$$r(s, q, \tau) = s - q \gamma \sigma^2 \tau,$$
$$\delta^{a*} + \delta^{b*} = \gamma \sigma^2 \tau + \frac{2}{\gamma} \operatorname{log1p}\!\left(\frac{\gamma}{\kappa}\right),$$
where $\operatorname{log1p}(x) = \ln(1 + x)$ preserves accuracy for small $\gamma / \kappa$. Symmetric half-spreads around $r(s, q, \tau)$ yield:
$$p^{b*}(s, q, \tau) = r(s, q, \tau) - \frac{\delta^{a*} + \delta^{b*}}{2}, \qquad p^{a*}(s, q, \tau) = r(s, q, \tau) + \frac{\delta^{a*} + \delta^{b*}}{2}.$$

---
---

## 3. Guéant–Lehalle–Tapia (GLT) Linearized HJB System (2012)

### 3.1 Value Function & Coupled Nonlinear ODE
On the bounded inventory grid $q \in \{-Q, \dots, +Q\}$ with terminal boundary condition $V_q(T) = -q S_T - \ell(q)$ (where $\ell(q)$ is a terminal inventory penalty, e.g., $c q^2$), factoring out wealth and mid-price dependence leads to value functions $h_q(\tau)$ satisfying:
$$\frac{dh_q}{d\tau} = -\frac{1}{2}\gamma \sigma^2 q^2 + \max_{\delta^a \ge 0} \frac{\lambda^a(\delta^a)}{\gamma}\Bigl(1 - e^{-\gamma(\delta^a + h_q - h_{q-1})}\Bigr) + \max_{\delta^b \ge 0} \frac{\lambda^b(\delta^b)}{\gamma}\Bigl(1 - e^{-\gamma(\delta^b + h_q - h_{q+1})}\Bigr),$$
with boundary shutoff at $q = +Q$ (no further bid accumulation $q+1 > Q$) and $q = -Q$ (no further ask shorting $q-1 < -Q$).

---

### 3.2 Cole–Hopf / Exponential Linearization: $\dot{\mathbf{v}}(\tau) = \mathbf{M}\mathbf{v}(\tau)$
Integrating the nonlinear ODE for $h_q(\tau)$ directly can suffer from stiffness and steep gradients near boundaries or large $\gamma$. Guéant, Lehalle, and Tapia introduce the exponential transformation:
$$v_q(\tau) = \exp\bigl(\kappa \, h_q(\tau)\bigr) \iff h_q(\tau) = \frac{1}{\kappa}\ln v_q(\tau), \qquad v_q(\tau) > 0.$$
Differentiating with respect to $\tau$ and substituting the optimal unconstrained quote offsets turns the system into a **linear constant-coefficient ODE system** on $\mathbf{v}(\tau) = \bigl(v_{-Q}(\tau), \dots, v_{+Q}(\tau)\bigr)^\top$:
$$\frac{d\mathbf{v}}{d\tau}(\tau) = \mathbf{M}\mathbf{v}(\tau), \qquad \mathbf{v}(0) = \exp\bigl(\kappa \, \mathbf{h}(0)\bigr).$$

Let $\alpha = \frac{\kappa}{\gamma} > 0$ and define the rate constant:
$$c_{\text{glt}} = A \left(1 + \frac{\gamma}{\kappa}\right)^{-\left(1 + \frac{\kappa}{\gamma}\right)} = A (1 + \alpha^{-1})^{-(1 + \alpha)}.$$
For each inventory index $i \in \{0, \dots, 2Q\}$ corresponding to $q_i = i - Q \in \{-Q, \dots, +Q\}$:
- **Diagonal entry (inventory risk + decay):**
  $$M_{i,i} = -\frac{1}{2}\kappa \gamma \sigma^2 q_i^2.$$
- **Off-diagonal ask-fill coupling ($q \to q - 1$, index $i \to i - 1$, when $q_i > -Q$):**
  $$M_{i,\, i-1} = c_{\text{glt}}.$$
- **Off-diagonal bid-fill coupling ($q \to q + 1$, index $i \to i + 1$, when $q_i < +Q$):**
  $$M_{i,\, i+1} = c_{\text{glt}}.$$

Because $\mathbf{M}$ is tridiagonal and constant in $\tau$, we can advance $\mathbf{v}(\tau)$ cleanly using 4th-order Runge–Kutta (RK4) or Padé matrix-exponential stepping (`expm`), recover $h_q(\tau) = \frac{1}{\kappa}\ln v_q(\tau)$, and compute the optimal quote offsets:
$$\delta_q^{a*}(\tau) = \frac{1}{\gamma}\operatorname{log1p}\!\left(\frac{\gamma}{\kappa}\right) + h_q(\tau) - h_{q-1}(\tau), \qquad \delta_q^{b*}(\tau) = \frac{1}{\gamma}\operatorname{log1p}\!\left(\frac{\gamma}{\kappa}\right) + h_q(\tau) - h_{q+1}(\tau),$$
respecting boundary shutoff at $q = \pm Q$.

---
---

## 4. Non-Monotonicity of AS Spread in Risk Aversion (gamma)

In the Avellaneda–Stoikov optimal spread expression,

$$S_{\text{AS}}(\gamma, \sigma, \tau, \kappa) = \gamma \sigma^2 \tau + \frac{2}{\gamma}\ln\!\left(1 + \frac{\gamma}{\kappa}\right),$$

the two terms pull in opposite directions as risk aversion $\gamma$ varies:

* **Inventory variance term** ($\gamma \sigma^2 \tau$): increases linearly with $\gamma$ and scales with $\sigma^2 \tau$.
* **Order-book / execution urgency term** ($\frac{2}{\gamma}\ln(1 + \gamma/\kappa)$): decreases strictly with $\gamma$ because higher risk aversion induces tighter quoting to clear inventory faster.

Consequently, $S_{\text{AS}}$ is **non-monotonic** in $\gamma$ across general parameter regimes: when $\sigma^2 \tau$ is small and $\kappa$ is moderate, the tightening liquidity term can outweigh the inventory term over intermediate ranges of $\gamma$, whereas at higher volatility $\sigma$ or longer horizon $\tau$, the $\gamma \sigma^2 \tau$ term dominates and spread increases monotonically with $\gamma$.

---
---

## 5. Hawkes Excitation & Stale-Quote Latency

Under self-exciting Hawkes flow in the simulator, arrival intensity responds to past order-flow clustering with excitation $\mathcal{E}_t$ and exponential decay over depth/offset $\delta$:

$$\lambda_t(\delta) = A\,(1 + \mathcal{E}_t)\,e^{-\kappa \delta}.$$

When quote cancellation/update latency $\Delta \tau > 0$ is present, quotes computed at earlier times lag current market state and inventory, reducing fill counts under rapid market shifts and eroding post-fill markout alpha.

---

