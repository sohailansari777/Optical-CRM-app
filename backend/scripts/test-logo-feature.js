import fs from 'node:fs';
import path from 'node:path';

async function testLogoFeature() {
  console.log('--- STARTING LOGO FEATURE TEST ---');

  // 1. Log in
  const loginRes = await fetch('http://localhost:5000/api/v1/auth/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      email: 'pos.test@sharmaeyecare.com',
      password: 'Password123!',
    }),
  });
  const loginData = await loginRes.json();
  if (!loginData.success) {
    throw new Error('Login failed: ' + JSON.stringify(loginData));
  }
  const token = loginData.data.accessToken;
  const shopId = loginData.data.shop.id;
  console.log('✅ Logged in successfully. Shop ID:', shopId);

  // 2. Sample 1x1 valid PNG base64 data URI
  const samplePngBase64 = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

  console.log('Testing 1: Uploading PNG Logo via base64 JSON payload...');
  const uploadRes = await fetch('http://localhost:5000/api/v1/shops/current/logo', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${token}`,
    },
    body: JSON.stringify({ image: samplePngBase64 }),
  });
  const uploadData = await uploadRes.json();
  console.log('Upload response:', JSON.stringify(uploadData, null, 2));

  if (!uploadData.success || !uploadData.data?.logoUrl) {
    throw new Error('Upload logo failed!');
  }
  const logoUrl = uploadData.data.logoUrl;
  console.log('✅ Logo uploaded with path:', logoUrl);

  // 3. Test static file serving
  console.log('Testing 2: Fetching uploaded logo static asset...');
  const staticRes = await fetch(`http://localhost:5000${logoUrl}`);
  console.log('Static file fetch status:', staticRes.status, 'Content-Type:', staticRes.headers.get('content-type'));
  if (staticRes.status !== 200) {
    throw new Error(`Static file fetch failed with status ${staticRes.status}`);
  }
  const fileBytes = await staticRes.arrayBuffer();
  console.log('✅ Static file served correctly, size:', fileBytes.byteLength, 'bytes');

  // 4. Test GET /shops/current
  console.log('Testing 3: Verifying shop profile persistence...');
  const shopRes = await fetch('http://localhost:5000/api/v1/shops/current', {
    headers: { 'Authorization': `Bearer ${token}` },
  });
  const shopData = await shopRes.json();
  if (shopData.data?.logoUrl !== logoUrl) {
    throw new Error(`Logo URL mismatch! Expected ${logoUrl}, got ${shopData.data?.logoUrl}`);
  }
  console.log('✅ Shop profile correctly persists logoUrl:', shopData.data.logoUrl);

  // 5. Test Replace Logo
  console.log('Testing 4: Replacing logo with a WebP base64...');
  // 1x1 transparent WebP base64
  const sampleWebpBase64 = 'data:image/webp;base64,UklGRkAAAABXRUJQVlA4IDQAAADwAQCdASoBAAEAAQAcJaACdLoB+AA/v24AAAD+/u5gAAAAAAAAAAAA/v7uYAAAAAAAAAAA';
  const replaceRes = await fetch('http://localhost:5000/api/v1/shops/current/logo', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${token}`,
    },
    body: JSON.stringify({ image: sampleWebpBase64 }),
  });
  const replaceData = await replaceRes.json();
  const newLogoUrl = replaceData.data?.logoUrl;
  console.log('Replaced logo URL:', newLogoUrl);
  if (newLogoUrl === logoUrl) {
    throw new Error('New logo URL should differ (cache-busting timestamp/extension)!');
  }
  console.log('✅ Logo replacement succeeded!');

  // 6. Test Delete Logo
  console.log('Testing 5: Deleting shop logo...');
  const deleteRes = await fetch('http://localhost:5000/api/v1/shops/current/logo', {
    method: 'DELETE',
    headers: { 'Authorization': `Bearer ${token}` },
  });
  const deleteData = await deleteRes.json();
  console.log('Delete response:', JSON.stringify(deleteData, null, 2));
  if (deleteData.data?.logoUrl !== '') {
    throw new Error('Logo URL was not cleared in shop profile!');
  }
  console.log('✅ Logo deleted successfully and cleared in MongoDB!');

  console.log('--- ALL LOGO BACKEND TESTS PASSED SUCCESSFULLY! ---');
}

testLogoFeature().catch((err) => {
  console.error('❌ Test failed:', err);
  process.exit(1);
});
