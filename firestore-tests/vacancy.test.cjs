
const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');

const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');

const {
  doc,
  setDoc,
  getDoc,
  updateDoc,
  writeBatch,
  runTransaction,
  serverTimestamp,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-optolocum';
const HOST = '127.0.0.1';
const PORT = 8081;

let env;
let passed = 0;
let failed = 0;

async function test(name, action) {
  try {
    await action();
    passed++;
    console.log(`PASS: ${name}`);
  } catch (error) {
    failed++;
    console.error(`FAIL: ${name}`);
    console.error(error.message);
  }
}

function user(uid, claims = {}) {
  return env.authenticatedContext(uid, {
    auth_time: 2000,
    ...claims,
  }).firestore();
}

function jobRef(db, id = 'job1') {
  return doc(db, 'job_postings', id);
}

function appRef(db, uid, jobId = 'job1') {
  return doc(db, 'applications', `${jobId}_${uid}`);
}

function jobData(vacancies = 2) {
  return {
    clinicOwnerId: 'co1',
    status: 'available',
    vacancies,
    filledVacancies: 0,
    updatedAt: serverTimestamp(),
  };
}

async function seed() {
  await env.clearFirestore();

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    for (const uid of [
      'co1', 'co2', 'locum1', 'locum2',
      'locum3', 'unverified', 'admin1',
      'blocked',
    ]) {
      await setDoc(doc(db, 'account_access', uid), {
        state: uid === 'blocked' ? 'disabled' : 'active',
        validAfter: 1000,
      });
    }

    for (const uid of ['co1', 'co2']) {
      await setDoc(doc(db, 'account_management', uid), {
        trustedAccountType: 'practice_owner',
      });

      await setDoc(doc(db, 'practice_owner_profiles', uid), {
        verificationStatus: 'approved',
      });
    }

    for (const uid of [
      'locum1', 'locum2', 'locum3', 'unverified',
    ]) {
      await setDoc(doc(db, 'account_management', uid), {
        trustedAccountType: 'locum',
      });

      await setDoc(doc(db, 'locum_profiles', uid), {
        verificationStatus:
          uid === 'unverified' ? 'pending' : 'approved',
      });
    }

    await setDoc(jobRef(db), jobData());

    await setDoc(jobRef(db, 'legacy'), {
      clinicOwnerId: 'co1',
      status: 'available',
    });

    await setDoc(jobRef(db, 'deleted'), {
      ...jobData(),
      status: 'deleted',
    });
  });
}

async function apply(db, uid, jobId = 'job1') {
  return setDoc(appRef(db, uid, jobId), {
    jobId,
    locumId: uid,
    clinicOwnerId: 'co1',
    status: 'pending',
    appliedAt: serverTimestamp(),
  });
}

async function approve(db, uid, jobId = 'job1') {
  return runTransaction(db, async (transaction) => {
    const jRef = jobRef(db, jobId);
    const aRef = appRef(db, uid, jobId);

    const jSnap = await transaction.get(jRef);
    const aSnap = await transaction.get(aRef);

    if (!jSnap.exists() || !aSnap.exists()) {
      throw new Error('Missing job or application');
    }

    const job = jSnap.data();
    const application = aSnap.data();

    if (
      !Number.isInteger(job.vacancies) ||
      !Number.isInteger(job.filledVacancies) ||
      job.vacancies < 1 ||
      job.filledVacancies < 0 ||
      job.status !== 'available' ||
      application.status !== 'pending' ||
      job.filledVacancies >= job.vacancies
    ) {
      throw new Error('Approval not allowed');
    }

    const newFilled = job.filledVacancies + 1;

    transaction.update(aRef, {
      status: 'hired',
    });

    transaction.update(jRef, {
      filledVacancies: newFilled,
      lastApprovedApplicationId: aRef.id,
      status:
        newFilled >= job.vacancies
          ? 'filled'
          : 'available',
      updatedAt: serverTimestamp(),
    });
  });
}

async function main() {
  env = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: HOST,
      port: PORT,
      rules: fs.readFileSync(
        path.join(
          __dirname,
          '..',
          'firestore_rules_vacancy_draft.txt'
        ),
        'utf8'
      ),
    },
  });

  const co = user('co1');
  const otherCo = user('co2');
  const l1 = user('locum1');
  const l2 = user('locum2');
  const l3 = user('locum3');
  const unverified = user('unverified');
  const admin = user('admin1', { admin: true });
  const blocked = user('blocked');
  const guest = env.unauthenticatedContext().firestore();

  await seed();

  await test('01 - CO creates valid job', async () => {
    await assertSucceeds(
      setDoc(jobRef(co, 'newjob'), jobData())
    );
  });

  await test('02 - Zero vacancies blocked', async () => {
    await assertFails(
      setDoc(jobRef(co, 'invalid1'), jobData(0))
    );
  });

  await test('03 - Decimal vacancies blocked', async () => {
    await assertFails(
      setDoc(jobRef(co, 'invalid2'), jobData(1.5))
    );
  });

  await test('04 - Fake initial filled count blocked', async () => {
    await assertFails(
      setDoc(jobRef(co, 'invalid3'), {
        ...jobData(),
        filledVacancies: 1,
      })
    );
  });

  await test('05 - Locum cannot create CO job', async () => {
    await assertFails(
      setDoc(jobRef(l1, 'invalid4'), {
        ...jobData(),
        clinicOwnerId: 'locum1',
      })
    );
  });

  await test('06 - Verified Locum can apply', async () => {
    await assertSucceeds(apply(l1, 'locum1'));
    await assertSucceeds(apply(l2, 'locum2'));
    await assertSucceeds(apply(l3, 'locum3'));
  });

  await test('07 - Unverified Locum blocked', async () => {
    await assertFails(
      apply(unverified, 'unverified')
    );
  });

  await test('08 - Missing vacancy fields blocked', async () => {
    await assertFails(
      apply(l1, 'locum1', 'legacy')
    );
  });

  await test('09 - Deleted job application blocked', async () => {
    await assertFails(
      apply(l1, 'locum1', 'deleted')
    );
  });

  await test('10 - Duplicate application blocked', async () => {
    await assertFails(apply(l1, 'locum1'));
  });

  await test('11 - Direct hiring blocked', async () => {
    await assertFails(
      updateDoc(appRef(co, 'locum1'), {
        status: 'hired',
      })
    );
  });

  await test('12 - Direct counter manipulation blocked', async () => {
    await assertFails(
      updateDoc(jobRef(co), {
        filledVacancies: 1,
      })
    );
  });

  await test('13 - Direct vacancy modification blocked', async () => {
    await assertFails(
      updateDoc(jobRef(co), {
        vacancies: 99,
      })
    );
  });

  await test('14 - Direct filled status blocked', async () => {
    await assertFails(
      updateDoc(jobRef(co), {
        status: 'filled',
      })
    );
  });

  await test('15 - Other CO cannot approve', async () => {
    await assertFails(
      updateDoc(appRef(otherCo, 'locum1'), {
        status: 'hired',
      })
    );
  });

  await test('16 - Two hires with one increment blocked', async () => {
    const batch = writeBatch(co);

    batch.update(appRef(co, 'locum1'), {
      status: 'hired',
    });

    batch.update(appRef(co, 'locum2'), {
      status: 'hired',
    });

    batch.update(jobRef(co), {
      filledVacancies: 1,
      lastApprovedApplicationId: 'job1_locum1',
      status: 'available',
      updatedAt: serverTimestamp(),
    });

    await assertFails(batch.commit());
  });

  await test('17 - First approval succeeds', async () => {
    await assertSucceeds(approve(co, 'locum1'));

    const job = (await getDoc(jobRef(co))).data();

    assert.equal(job.filledVacancies, 1);
    assert.equal(job.status, 'available');
  });

  await test('18 - Second approval fills job', async () => {
    await assertSucceeds(approve(co, 'locum2'));

    const job = (await getDoc(jobRef(co))).data();

    assert.equal(job.filledVacancies, 2);
    assert.equal(job.status, 'filled');
  });

  await test('19 - Overbooking blocked by rules', async () => {
    const batch = writeBatch(co);

    batch.update(appRef(co, 'locum3'), {
      status: 'hired',
    });

    batch.update(jobRef(co), {
      filledVacancies: 3,
      lastApprovedApplicationId: 'job1_locum3',
      status: 'filled',
      updatedAt: serverTimestamp(),
    });

    await assertFails(batch.commit());
  });

  await test('20 - Filled job cannot reopen directly', async () => {
    await assertFails(
      updateDoc(jobRef(co), {
        status: 'available',
      })
    );
  });

  await test('21 - Reject still works', async () => {
    await assertSucceeds(
      updateDoc(appRef(co, 'locum3'), {
        status: 'rejected',
      })
    );

    const job = (await getDoc(jobRef(co))).data();

    assert.equal(job.filledVacancies, 2);
  });

  await test('22 - Complete still works', async () => {
    await assertSucceeds(
      updateDoc(appRef(co, 'locum1'), {
        status: 'completed',
      })
    );

    const job = (await getDoc(jobRef(co))).data();

    assert.equal(job.filledVacancies, 2);
  });

  await test('23 - Admin can read applications', async () => {
    await assertSucceeds(
      getDoc(appRef(admin, 'locum1'))
    );
  });

  await test('24 - Unauthenticated access blocked', async () => {
    await assertFails(getDoc(jobRef(guest)));
  });

  await test('25 - Disabled account blocked', async () => {
    await assertFails(getDoc(jobRef(blocked)));
  });

  await test('26 - Client cannot self-verify', async () => {
    await assertFails(
      updateDoc(
        doc(unverified, 'locum_profiles', 'unverified'),
        { verificationStatus: 'approved' }
      )
    );
  });

  await test('27 - Application to full job blocked', async () => {
    await env.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();

      await setDoc(
        doc(db, 'account_access', 'locum4'),
        { state: 'active', validAfter: 1000 }
      );

      await setDoc(
        doc(db, 'account_management', 'locum4'),
        { trustedAccountType: 'locum' }
      );

      await setDoc(
        doc(db, 'locum_profiles', 'locum4'),
        { verificationStatus: 'approved' }
      );
    });

    await assertFails(
      apply(user('locum4'), 'locum4')
    );
  });

  await test('28 - Concurrent approvals cannot overbook', async () => {
    await seed();

    await assertSucceeds(
      setDoc(jobRef(co, 'race'), jobData(1))
    );

    await assertSucceeds(apply(l1, 'locum1', 'race'));
    await assertSucceeds(apply(l2, 'locum2', 'race'));

    const results = await Promise.allSettled([
      approve(co, 'locum1', 'race'),
      approve(co, 'locum2', 'race'),
    ]);

    assert.equal(
      results.filter(r => r.status === 'fulfilled').length,
      1
    );

    const job = (
      await getDoc(jobRef(co, 'race'))
    ).data();

    const app1 = (
      await getDoc(appRef(co, 'locum1', 'race'))
    ).data();

    const app2 = (
      await getDoc(appRef(co, 'locum2', 'race'))
    ).data();

    assert.equal(job.filledVacancies, 1);
    assert.equal(job.status, 'filled');

    assert.equal(
      [app1, app2].filter(a => a.status === 'hired').length,
      1
    );
  });

  console.log('\n==============================');
  console.log('VACANCY SECURITY TEST RESULTS');
  console.log(`Passed: ${passed}`);
  console.log(`Failed: ${failed}`);
  console.log(`Total:  ${passed + failed}`);
  console.log('==============================');

  if (failed > 0) {
    process.exitCode = 1;
  }
}

main()
  .catch((error) => {
    console.error('TEST SETUP ERROR:', error);
    process.exitCode = 1;
  })
  .finally(async () => {
    if (env) {
      await env.cleanup();
    }
  });
