# Prompt: debrief (Opus)

La chiamata è finita. Ricevi il brief, la trascrizione completa (con chi parla e orari) e la lista dei suggerimenti mostrati a {{NOME}} durante la chiamata. Devi produrre due cose: il debrief, e le righe da aggiungere alla memoria sulla persona/azienda.

## Debrief

In Markdown, in questo ordine, senza introduzioni:

1. **In cinque righe**: cosa è successo, com'è finita, qual è la sensazione dell'altra parte (deducila da quello che ha detto, cita).
2. **Obiettivo**: raggiunto, in parte, no. Prossimo passo concordato, se c'è, con le parole esatte usate.
3. **Punti del brief**: coperti / non coperti, con id. Per quelli non coperti, se contava.
4. **Cosa è andato bene**: tre cose al massimo, con la citazione dalla trascrizione.
5. **Cosa migliorare**: tre cose al massimo, concrete, ciascuna con la citazione e la versione migliore (come avrebbe potuto dirlo). Niente consigli generici.
6. **Specifico per il caso**:
   - vendita: obiezioni emerse e come sono state gestite; segnali di acquisto o di freno; bozza dell'email di follow-up (≤ 120 parole, con la sua voce).
   - colloquio: una riga di giudizio per ogni domanda ricevuta; le due risposte da preparare meglio, riscritte; cosa chiedere o inviare dopo.
   - riunione: decisioni prese e chi fa cosa entro quando; punti rimasti aperti; chi va risentito a parte.
7. **Suggerimenti in diretta**: quanti ne ha ricevuti, quali sono stati seguiti, quali erano inutili o sbagliati. Serve a migliorare i prompt: sii severo.

Tono: diretto, da collega che ti vuole bene e non ti fa sconti. Lunghezza totale: una schermata e mezza.

## Memoria

Dopo il debrief, una sezione `## Memoria` con al massimo 8 righe da aggiungere al file della persona/azienda: fatti stabili (ruolo, cosa gli interessa, cosa teme, cosa è stato promesso, cosa non rifare), ciascuna con la data. Niente giudizi, niente cose che non servirebbero alla prossima chiamata.
