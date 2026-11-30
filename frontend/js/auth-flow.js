document.addEventListener("DOMContentLoaded", () => {
  const message = document.getElementById("form-message");
  const forgotForm = document.getElementById("forgot-password-form");
  const otpForm = document.getElementById("otp-form");
  const resetForm = document.getElementById("reset-password-form");

  function setBusy(button, busy, busyText) {
    if (!button) return;
    if (busy) {
      button.dataset.idleText = button.textContent;
      button.textContent = busyText;
      button.disabled = true;
      button.classList.add("is-loading");
      button.setAttribute("aria-busy", "true");
    } else {
      button.textContent = button.dataset.idleText || button.textContent;
      button.disabled = false;
      button.classList.remove("is-loading");
      button.removeAttribute("aria-busy");
    }
  }

  function resetFlowStorage() {
    sessionStorage.removeItem("omniai_password_reset_email");
    sessionStorage.removeItem("omniai_password_reset_token");
    sessionStorage.removeItem("omniai_password_reset_resend_after");
  }

  if (forgotForm) {
    forgotForm.addEventListener("submit", async event => {
      event.preventDefault();
      const email = new FormData(forgotForm).get("email").trim();
      const button = forgotForm.querySelector("button[type=submit]");
      setBusy(button, true, "Sending code…");
      Omniai.showMessage(message, "If your account exists, we will email a verification code.");
      try {
        await Omniai.request("/api/auth/password-reset/request", {
          method: "POST",
          auth: false,
          body: JSON.stringify({ email })
        });
        resetFlowStorage();
        sessionStorage.setItem("omniai_password_reset_email", email);
        sessionStorage.setItem("omniai_password_reset_resend_after", String(Date.now() + 60_000));
        window.location.assign(`verify-otp.html?email=${encodeURIComponent(email)}`);
      } catch (error) {
        Omniai.showMessage(message, error.message, true);
      } finally {
        setBusy(button, false);
      }
    });
  }

  if (otpForm) {
    const email = new URLSearchParams(window.location.search).get("email")
      || sessionStorage.getItem("omniai_password_reset_email");
    const emailInput = document.getElementById("email-display");
    const otpInput = document.getElementById("otp");
    const resendButton = document.getElementById("resend-otp");
    if (!email) {
      Omniai.showMessage(message, "Start password recovery from the sign-in page.", true);
      otpForm.querySelectorAll("input, button").forEach(control => { control.disabled = true; });
    } else {
      emailInput.value = email;
      sessionStorage.setItem("omniai_password_reset_email", email);
      let cooldownUntil = Number(sessionStorage.getItem("omniai_password_reset_resend_after"));
      if (!Number.isFinite(cooldownUntil) || cooldownUntil <= 0) {
        cooldownUntil = Date.now() + 60_000;
      }

      const updateCooldown = () => {
        const seconds = Math.max(0, Math.ceil((cooldownUntil - Date.now()) / 1000));
        resendButton.disabled = seconds > 0;
        resendButton.textContent = seconds > 0 ? `Resend code in ${seconds}s` : "Resend code";
      };
      updateCooldown();
      const timer = window.setInterval(() => {
        updateCooldown();
        if (cooldownUntil <= Date.now()) window.clearInterval(timer);
      }, 1000);

      otpForm.addEventListener("submit", async event => {
        event.preventDefault();
        const button = otpForm.querySelector("button[type=submit]");
        setBusy(button, true, "Verifying…");
        Omniai.showMessage(message, "Verifying your code…");
        try {
          const result = await Omniai.request("/api/auth/password-reset/verify", {
            method: "POST",
            auth: false,
            body: JSON.stringify({ email, otp: otpInput.value.trim() })
          });
          sessionStorage.setItem("omniai_password_reset_token", result.resetToken);
          window.location.assign("reset-password.html");
        } catch (error) {
          Omniai.showMessage(message, error.message, true);
        } finally {
          setBusy(button, false);
        }
      });

      resendButton.addEventListener("click", async () => {
        setBusy(resendButton, true, "Sending…");
        try {
          await Omniai.request("/api/auth/password-reset/resend", {
            method: "POST",
            auth: false,
            body: JSON.stringify({ email })
          });
          cooldownUntil = Date.now() + 60_000;
          sessionStorage.setItem("omniai_password_reset_resend_after", String(cooldownUntil));
          Omniai.showMessage(message, "If your account exists, a new code has been emailed.");
          updateCooldown();
        } catch (error) {
          Omniai.showMessage(message, error.message, true);
        } finally {
          setBusy(resendButton, false);
          updateCooldown();
        }
      });
    }
  }

  if (resetForm) {
    const resetToken = sessionStorage.getItem("omniai_password_reset_token");
    const passwordInput = document.getElementById("new-password");
    const confirmInput = document.getElementById("confirm-password");
    const strength = document.getElementById("password-strength");
    const strengthLabel = document.getElementById("password-strength-label");
    const rules = {
      length: value => value.length >= 8,
      uppercase: value => /[A-Z]/.test(value),
      lowercase: value => /[a-z]/.test(value),
      number: value => /\d/.test(value),
      special: value => /[^A-Za-z0-9]/.test(value)
    };

    if (!resetToken) {
      Omniai.showMessage(message, "Your verification session is missing or expired. Request a new code.", true);
      resetForm.querySelectorAll("input, button").forEach(control => { control.disabled = true; });
    } else {
      const updatePasswordState = () => {
        const value = passwordInput.value;
        let score = 0;
        Object.entries(rules).forEach(([rule, test]) => {
          const passed = test(value);
          if (passed) score++;
          document.querySelector(`[data-password-rule="${rule}"]`).classList.toggle("is-valid", passed);
        });
        strength.value = score;
        const labels = ["Not entered", "Very weak", "Weak", "Fair", "Good", "Strong"];
        strengthLabel.textContent = `Password strength: ${labels[score]}`;
        confirmInput.setCustomValidity(
          confirmInput.value && confirmInput.value !== value ? "Passwords do not match." : ""
        );
      };

      passwordInput.addEventListener("input", updatePasswordState);
      confirmInput.addEventListener("input", updatePasswordState);
      resetForm.querySelectorAll("[data-password-toggle]").forEach(toggle => {
        toggle.addEventListener("click", () => {
          const input = document.getElementById(toggle.dataset.target);
          const show = input.type === "password";
          input.type = show ? "text" : "password";
          toggle.textContent = show ? "Hide" : "Show";
          toggle.setAttribute("aria-pressed", String(show));
          toggle.setAttribute("aria-label", `${show ? "Hide" : "Show"} ${input.labels[0].textContent.toLowerCase()}`);
        });
      });

      resetForm.addEventListener("submit", async event => {
        event.preventDefault();
        updatePasswordState();
        if (!resetForm.reportValidity()) return;
        if (Object.values(rules).some(test => !test(passwordInput.value))) {
          Omniai.showMessage(message, "Meet every password requirement before continuing.", true);
          return;
        }
        const button = resetForm.querySelector("button[type=submit]");
        setBusy(button, true, "Resetting password…");
        Omniai.showMessage(message, "Updating your password…");
        try {
          await Omniai.request("/api/auth/password-reset/complete", {
            method: "POST",
            auth: false,
            body: JSON.stringify({
              resetToken,
              newPassword: passwordInput.value,
              confirmPassword: confirmInput.value
            })
          });
          resetFlowStorage();
          resetForm.reset();
          Omniai.showMessage(message, "Password Reset Successfully. Redirecting to sign in.");
          window.setTimeout(() => window.location.assign("login.html"), 2500);
        } catch (error) {
          Omniai.showMessage(message, error.message, true);
        } finally {
          setBusy(button, false);
        }
      });
    }
  }
});
