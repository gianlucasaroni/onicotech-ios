# Auto-Rinnovo Firma Onicotech (iOS + Apple Watch)

Con un Apple ID gratuito (*Personal Team*) la firma dell'app scade ogni **7 giorni**.  
Questi script compilano in **Release**, rinnovano la firma e reinstallano su iPhone (e Apple Watch) **senza aprire Xcode**.

---

## Comandi Rapidi

Esegui i comandi dalla cartella `onicotech-ios` sul Mac:

### 1. Rinnovo manuale immediato (con scelta interattiva del dispositivo)
```bash
./scripts/resign-and-install.sh
```
Quando lo lanci senza `--device`, mostra la lista numerata di tutti gli iPhone/iPad abbinati (con stato USB/Wi-Fi/offline) e ti fa scegliere su quale installare (Invio seleziona `[1]`).

Opzioni utili:
- Saltare la scelta e puntare direttamente a un dispositivo per nome o UDID:
  ```bash
  ./scripts/resign-and-install.sh --device "iPhone di Gianluca"
  ```
- Specificare un Apple Development Team diverso:
  ```bash
  ./scripts/resign-and-install.sh --team "<TEAM_ID>"
  ```
- Saltare l'installazione diretta dell'Apple Watch:
  ```bash
  ./scripts/resign-and-install.sh --no-watch
  ```

---

### 2. Attivare il rinnovo automatico (Lunedì e Giovedì alle 21:00)
```bash
./scripts/setup-auto-resign.sh
```
Oppure vincolandolo a un dispositivo specifico:
```bash
./scripts/setup-auto-resign.sh --device "iPhone di Gianluca"
```
> Se il Mac è spento/in stop alle 21:00, macOS esegue automaticamente il rinnovo appena il Mac si risveglia.

---

### 3. Fermare / disattivare il rinnovo automatico
```bash
./scripts/setup-auto-resign.sh --uninstall
```

---

### 4. Controllare stato e log
- Verificare se il job automatico è attivo:
  ```bash
  launchctl list | grep cc.gslab.onicotech.autoresign
  ```
- Leggere i log dell'ultimo rinnovo:
  ```bash
  cat ~/Library/Logs/onicotech-autoresign.log
  ```
- Seguire il log in tempo reale:
  ```bash
  tail -f ~/Library/Logs/onicotech-autoresign.log
  ```

---

## Requisiti
- iPhone abbinato al Mac via **USB** oppure sulla **stessa rete Wi-Fi** (con *Connect via Network* attivo una prima volta in `Xcode → Window → Devices and Simulators`) e sbloccato.
- Mac acceso/svegliato con Xcode installato (non serve tenerlo aperto).
