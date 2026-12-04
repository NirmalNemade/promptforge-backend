import { useMemo, useState } from 'react';
import { Delete, Divide, Minus, Plus, X } from 'lucide-react';

type Operator = '+' | '-' | '×' | '÷';

const buttons: Array<{ label: string; kind: 'digit' | 'op' | 'action' }> = [
  { label: 'C', kind: 'action' },
  { label: '±', kind: 'action' },
  { label: '%', kind: 'action' },
  { label: '÷', kind: 'op' },
  { label: '7', kind: 'digit' },
  { label: '8', kind: 'digit' },
  { label: '9', kind: 'digit' },
  { label: '×', kind: 'op' },
  { label: '4', kind: 'digit' },
  { label: '5', kind: 'digit' },
  { label: '6', kind: 'digit' },
  { label: '-', kind: 'op' },
  { label: '1', kind: 'digit' },
  { label: '2', kind: 'digit' },
  { label: '3', kind: 'digit' },
  { label: '+', kind: 'op' },
  { label: '0', kind: 'digit' },
  { label: '.', kind: 'digit' },
  { label: '=', kind: 'action' },
];

function operate(a: number, b: number, op: Operator): number {
  switch (op) {
    case '+':
      return a + b;
    case '-':
      return a - b;
    case '×':
      return a * b;
    case '÷':
      return b === 0 ? NaN : a / b;
    default:
      return b;
  }
}

export default function Calculator() {
  const [display, setDisplay] = useState('0');
  const [stored, setStored] = useState<number | null>(null);
  const [pendingOp, setPendingOp] = useState<Operator | null>(null);
  const [resetOnInput, setResetOnInput] = useState(false);

  const expression = useMemo(() => {
    if (stored === null || !pendingOp) return 'Neon Calc';
    return `${stored} ${pendingOp}`;
  }, [stored, pendingOp]);

  const inputDigit = (digit: string) => {
    if (digit === '.' && display.includes('.')) return;
    if (resetOnInput) {
      setDisplay(digit === '.' ? '0.' : digit);
      setResetOnInput(false);
      return;
    }
    if (display === '0' && digit !== '.') {
      setDisplay(digit);
      return;
    }
    setDisplay((prev) => prev + digit);
  };

  const clearAll = () => {
    setDisplay('0');
    setStored(null);
    setPendingOp(null);
    setResetOnInput(false);
  };

  const toggleSign = () => {
    setDisplay((prev) => (prev.startsWith('-') ? prev.slice(1) : prev === '0' ? prev : `-${prev}`));
  };

  const applyPercent = () => {
    const value = parseFloat(display);
    if (Number.isNaN(value)) return;
    setDisplay(String(value / 100));
    setResetOnInput(true);
  };

  const chooseOperator = (op: Operator) => {
    const current = parseFloat(display);
    if (stored !== null && pendingOp && !resetOnInput) {
      const result = operate(stored, current, pendingOp);
      setStored(result);
      setDisplay(String(result));
    } else {
      setStored(current);
    }
    setPendingOp(op);
    setResetOnInput(true);
  };

  const evaluate = () => {
    if (stored === null || !pendingOp) return;
    const current = parseFloat(display);
    const result = operate(stored, current, pendingOp);
    setDisplay(Number.isNaN(result) ? 'Error' : String(result));
    setStored(null);
    setPendingOp(null);
    setResetOnInput(true);
  };

  const backspace = () => {
    if (resetOnInput || display === 'Error') {
      clearAll();
      return;
    }
    if (display.length <= 1) {
      setDisplay('0');
      return;
    }
    setDisplay(display.slice(0, -1));
  };

  const onPress = (label: string, kind: 'digit' | 'op' | 'action') => {
    if (kind === 'digit') {
      inputDigit(label);
      return;
    }
    if (kind === 'op') {
      chooseOperator(label as Operator);
      return;
    }
    if (label === 'C') clearAll();
    if (label === '±') toggleSign();
    if (label === '%') applyPercent();
    if (label === '=') evaluate();
  };

  const opIcon = (label: string) => {
    if (label === '+') return <Plus className="w-5 h-5" />;
    if (label === '-') return <Minus className="w-5 h-5" />;
    if (label === '×') return <X className="w-5 h-5" />;
    if (label === '÷') return <Divide className="w-5 h-5" />;
    return null;
  };

  return (
    <section
      className="w-full max-w-sm rounded-3xl border border-white/10 bg-white/5 p-6 shadow-[0_0_60px_rgba(56,189,248,0.15)] backdrop-blur-xl"
      aria-label="Calculator"
    >
      <header className="mb-6 flex items-center justify-between text-sm text-slate-400">
        <span className="font-mono tracking-widest uppercase">{expression}</span>
        <button
          type="button"
          onClick={backspace}
          aria-label="Backspace"
          className="rounded-xl border border-white/10 bg-white/5 p-2 text-cyan-300 transition hover:border-cyan-400/40 hover:text-cyan-200"
        >
          <Delete className="w-4 h-4" />
        </button>
      </header>

      <div className="mb-6 rounded-2xl border border-white/10 bg-black/30 px-4 py-5 text-right font-mono text-4xl text-white shadow-inner">
        {display}
      </div>

      <div className="grid grid-cols-4 gap-3">
        {buttons.map((btn) => {
          const isOp = btn.kind === 'op';
          const isEquals = btn.label === '=';
          const isZero = btn.label === '0';
          return (
            <button
              key={btn.label}
              type="button"
              onClick={() => onPress(btn.label, btn.kind)}
              className={[
                'h-14 rounded-2xl border text-lg font-medium transition duration-200',
                isZero ? 'col-span-2' : '',
                isOp || isEquals
                  ? 'border-cyan-400/30 bg-cyan-500/15 text-cyan-100 shadow-[0_0_20px_rgba(34,211,238,0.2)] hover:bg-cyan-400/25'
                  : 'border-white/10 bg-white/5 text-slate-100 hover:border-white/20 hover:bg-white/10',
                isEquals ? 'shadow-[0_0_28px_rgba(34,211,238,0.35)]' : '',
              ].join(' ')}
              aria-label={btn.label}
            >
              {isOp ? opIcon(btn.label) ?? btn.label : btn.label}
            </button>
          );
        })}
      </div>
    </section>
  );
}
