// Sign-in and database. On localhost this talks to the Firebase emulators.
import { initializeApp } from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-app.js';
import * as A from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-auth.js';
import * as D from 'https://www.gstatic.com/firebasejs/12.6.0/firebase-database.js';

const local = ['localhost', '127.0.0.1'].includes(location.hostname);

// Firebase Hosting serves the project's own settings at this address.
const config = local
  ? { apiKey: 'demo', projectId: 'demo-valkry', databaseURL: 'http://127.0.0.1:9000?ns=demo-valkry-default-rtdb' }
  : await (await fetch('/__/firebase/init.json')).json();

const app = initializeApp(config);
const auth = A.getAuth(app);
const db = D.getDatabase(app);
if (local) A.connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });

export const onUser = f => A.onAuthStateChanged(auth, f);
export const signIn = (email, password) => A.signInWithEmailAndPassword(auth, email, password);
export const signOut = () => A.signOut(auth);
export const resetPassword = email => A.sendPasswordResetEmail(auth, email);

/** Calls [f] now and on every change. Returns a function that stops it. */
export const watch = (path, f, failed) => D.onValue(D.ref(db, path), s => f(s.val()), failed);
export const read = async path => (await D.get(D.ref(db, path))).val();
export const update = (path, values) => D.update(path ? D.ref(db, path) : D.ref(db), values);
