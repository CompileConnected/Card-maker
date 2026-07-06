import React, { useCallback, useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import sampleCard from '../../../packages/card_core/test/fixtures/business_card_v1.json';
import './style.css';

const FLUTTER_ORIGIN = 'http://127.0.0.1:8080';
const MAX_MESSAGE_LENGTH = 64 * 1024;
const REQUEST_TIMEOUT_MS = 10_000;
const HANDSHAKE_INTERVAL_MS = 2_000;

function prettyJson(value) {
  return JSON.stringify(value, null, 2);
}

function App() {
  const frameRef = useRef(null);
  const frameLoaded = useRef(false);
  const requestTimerRef = useRef(null);
  const requestIdRef = useRef(null);
  const [cardJson, setCardJson] = useState(() => prettyJson(sampleCard));
  const [connected, setConnected] = useState(false);
  const [output, setOutput] = useState('No response received yet.');
  const [feedback, setFeedback] = useState(null);
  const [feedbackIsError, setFeedbackIsError] = useState(false);

  const sendPing = useCallback(() => {
    if (!frameLoaded.current) return;
    frameRef.current?.contentWindow?.postMessage(
      JSON.stringify({ type: 'cardmaker:ping' }),
      FLUTTER_ORIGIN,
    );
  }, []);

  useEffect(() => {
    const onMessage = (event) => {
      const frameWindow = frameRef.current?.contentWindow;
      if (!frameWindow || event.origin !== FLUTTER_ORIGIN || event.source !== frameWindow) return;
      if (typeof event.data !== 'string' || event.data.length > MAX_MESSAGE_LENGTH) return;

      let message;
      try {
        message = JSON.parse(event.data);
      } catch {
        return;
      }
      if (!message || typeof message !== 'object' || Array.isArray(message)) return;

      if (message.type === 'cardmaker:ready') {
        setConnected(true);
        return;
      }

      const requestId = requestIdRef.current;
      if (!requestId || message.requestId !== requestId) return;
      if (message.type === 'cardmaker:result') {
        if (message.card?.version !== 1 ||
            !['id', 'name', 'role', 'email'].every((field) => typeof message.card[field] === 'string')) return;
        window.clearTimeout(requestTimerRef.current);
        requestTimerRef.current = null;
        requestIdRef.current = null;
        setOutput(prettyJson(message.card));
        setFeedback('Round trip completed.');
        setFeedbackIsError(false);
      } else if (message.type === 'cardmaker:error' && typeof message.message === 'string') {
        window.clearTimeout(requestTimerRef.current);
        requestTimerRef.current = null;
        requestIdRef.current = null;
        setFeedback(`Flutter rejected the card: ${message.message}`);
        setFeedbackIsError(true);
      }
    };

    window.addEventListener('message', onMessage);
    return () => {
      window.removeEventListener('message', onMessage);
      window.clearTimeout(requestTimerRef.current);
    };
  }, []);

  useEffect(() => {
    if (connected) return;
    sendPing();
    const handshakeTimer = window.setInterval(sendPing, HANDSHAKE_INTERVAL_MS);
    return () => window.clearInterval(handshakeTimer);
  }, [connected, sendPing]);

  const handleFrameLoad = () => {
    frameLoaded.current = true;
    window.clearTimeout(requestTimerRef.current);
    requestTimerRef.current = null;
    requestIdRef.current = null;
    setConnected(false);
    setFeedback(null);
    setFeedbackIsError(false);
    sendPing();
  };

  const sendCard = (event) => {
    event.preventDefault();
    let card;
    try {
      card = JSON.parse(cardJson);
    } catch (error) {
      setFeedback(`Enter valid JSON: ${error.message}`);
      setFeedbackIsError(true);
      return;
    }
    if (!connected) {
      setFeedback('The Flutter preview is not connected yet. Rechecking connection…');
      setFeedbackIsError(true);
      sendPing();
      return;
    }

    const requestId = globalThis.crypto?.randomUUID?.() ?? `${Date.now()}-${Math.random().toString(36).slice(2)}`;
    const message = JSON.stringify({ type: 'cardmaker:round-trip', requestId, card });
    if (message.length > MAX_MESSAGE_LENGTH) {
      setFeedback('Contact JSON is too large to send.');
      setFeedbackIsError(true);
      return;
    }
    requestIdRef.current = requestId;
    window.clearTimeout(requestTimerRef.current);
    requestTimerRef.current = window.setTimeout(() => {
      if (requestIdRef.current !== requestId) return;
      requestIdRef.current = null;
      setFeedback('No response from Flutter. Check the preview and try again.');
      setFeedbackIsError(true);
    }, REQUEST_TIMEOUT_MS);
    setFeedback('Sending card to Flutter…');
    setFeedbackIsError(false);

    frameRef.current?.contentWindow?.postMessage(message, FLUTTER_ORIGIN);
  };

  return (
    <main className="page-shell">
      <header className="page-heading">
        <h1>React host demo</h1>
        <p className="intro">Send versioned contact JSON to the Flutter preview and inspect its response.</p>
      </header>

      <section className="preview-panel" aria-label="Flutter preview">
        <div className="section-heading">
          <h2>Flutter preview</h2>
          <p className={`connection ${connected ? 'is-connected' : ''}`} role="status">
            <span className="connection-dot" aria-hidden="true" />
            {connected ? 'Connected' : 'Connecting'}
          </p>
        </div>
        <iframe
          ref={frameRef}
          src={`${FLUTTER_ORIGIN}/`}
          title="Cardmaker Flutter preview"
          onLoad={handleFrameLoad}
        />
      </section>

      <div className="exchange-grid">
        <form className="card-panel" onSubmit={sendCard}>
          <label className="field-label" htmlFor="card-json">Contact JSON · v1</label>
          <p className="field-hint" id="card-json-hint">Edit the payload before sending it to Flutter.</p>
          <textarea
            id="card-json"
            aria-describedby="card-json-hint"
            spellCheck="false"
            value={cardJson}
            onChange={(event) => setCardJson(event.target.value)}
          />
          <div className="form-footer">
            <p className={`feedback ${feedbackIsError ? 'feedback-error' : ''}`} role={feedbackIsError ? 'alert' : 'status'}>
              {feedback ?? (connected ? 'Ready to send.' : 'Waiting for Flutter…')}
            </p>
            <button type="submit" disabled={!connected}>Send to Flutter</button>
          </div>
        </form>

        <section className="card-panel result-panel" aria-labelledby="result-heading">
          <h2 className="field-label" id="result-heading">Flutter response</h2>
          <p className="field-hint">The last valid response is kept if a request fails.</p>
          <pre id="round-trip-output" aria-live="polite">{output}</pre>
        </section>
      </div>
    </main>
  );
}

createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
