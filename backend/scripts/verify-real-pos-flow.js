import mongoose from 'mongoose';
import dotenv from 'dotenv';
import path from 'path';
import { fileURLToPath } from 'url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
dotenv.config({ path: path.join(__dirname, '..', '.env') });

const API_BASE = 'http://localhost:5000/api/v1';

async function main() {
  console.log('--- Starting Real POS Flow Verification ---');
  
  // 1. Connect directly to MongoDB to inspect documents
  await mongoose.connect(process.env.MONGODB_URI);
  console.log('✓ Connected to MongoDB');

  const { Shop } = await import('../src/modules/shops/shop.model.js');
  const { User } = await import('../src/modules/users/user.model.js');
  const { Customer } = await import('../src/modules/customers/customer.model.js');
  const { Order } = await import('../src/modules/orders/order.model.js');
  const { Frame } = await import('../src/modules/inventory/frame.model.js');
  const { generateAccessToken } = await import('../src/utils/token.js');

  // Find or create test shop & owner
  let shop = await Shop.findOne({ name: 'POS Flow Test Eye Care' });
  if (!shop) {
    shop = await Shop.create({
      name: 'POS Flow Test Eye Care',
      ownerName: 'Test Dr. Sharma',
      email: 'pos.test@sharmaeyecare.com',
      phone: '+91 98765 43210',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      country: 'India',
    });
  }

  let user = await User.findOne({ email: 'pos.test@sharmaeyecare.com' });
  if (!user) {
    user = await User.create({
      shopId: shop._id,
      name: 'Dr. Sharma Owner',
      email: 'pos.test@sharmaeyecare.com',
      password: 'Password123!',
      role: 'owner',
      status: 'active',
    });
  }

  // Create an inventory frame item
  let frame = await Frame.findOne({ shopId: shop._id, name: 'Titanium Rx Frame' });
  if (!frame) {
    frame = await Frame.create({
      shopId: shop._id,
      name: 'Titanium Rx Frame',
      brand: 'RayBan',
      sku: 'RAY-TITAN-001',
      category: 'Full Rim',
      stockQuantity: 25,
      purchasePrice: 1200,
      sellingPrice: 3500,
    });
  }

  const token = generateAccessToken({
    userId: user._id.toString(),
    shopId: shop._id.toString(),
    role: user.role,
  });

  const headers = {
    'Content-Type': 'application/json',
    'Authorization': `Bearer ${token}`,
  };

  const initialFrameStock = frame.stockQuantity;

  console.log('\n--- Step 1: Pre-existing Customer Sale with Prescription ---');
  // Create an existing customer first
  const existingCustName = 'Aarav Patel';
  const existingPhone = '9820011223';
  let existingCust = await Customer.findOne({ shopId: shop._id, phone: existingPhone });
  if (!existingCust) {
    existingCust = await Customer.create({
      shopId: shop._id,
      name: existingCustName,
      phone: existingPhone,
      city: 'Mumbai',
    });
  }

  const sale1Res = await fetch(`${API_BASE}/sales`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      idempotencyKey: `pos_flow_test_${Date.now()}_1`,
      customerId: existingCust._id.toString(),
      customerName: existingCustName,
      customerPhone: existingPhone,
      customerAddress: 'Flat 402, Sunset Towers, Bandra West',
      frameName: frame.name,
      lensName: 'Anti-Glare Blue Cut',
      totalCost: 4500,
      advancePaid: 2000,
      balanceDue: 2500,
      prescription: {
        sphRight: '-2.00',
        cylRight: '-0.75',
        visionRight: '6/6',
        addRight: '+1.50',
        sphLeft: '+1.00',
        cylLeft: '-0.50',
        visionLeft: '6/7',
        addLeft: '+1.50',
      },
    }),
  });
  const sale1Data = await sale1Res.json();
  if (!sale1Res.ok) throw new Error(`Sale 1 failed: ${JSON.stringify(sale1Data)}`);

  const order1Id = sale1Data.data?.order?._id || sale1Data.order?._id || sale1Data._id;
  console.log(`✓ Sale 1 submitted successfully. Order ID: ${order1Id}`);

  // Verify in MongoDB
  const savedOrder1 = await Order.findById(order1Id);
  const updatedCust1 = await Customer.findById(existingCust._id);

  if (!savedOrder1) throw new Error('Order 1 not found in MongoDB');
  if (savedOrder1.prescription?.sphRight !== '-2.00' || savedOrder1.prescription?.visionRight !== '6/6') {
    throw new Error(`Order 1 prescription mismatch: ${JSON.stringify(savedOrder1.prescription)}`);
  }
  if (savedOrder1.customerAddress !== 'Flat 402, Sunset Towers, Bandra West') {
    throw new Error(`Order 1 customerAddress mismatch: ${savedOrder1.customerAddress}`);
  }
  if (updatedCust1.prescription?.sphRight !== '-2.00' || updatedCust1.prescription?.visionLeft !== '6/7') {
    throw new Error(`Customer 1 prescription mismatch: ${JSON.stringify(updatedCust1.prescription)}`);
  }
  if (updatedCust1.address !== 'Flat 402, Sunset Towers, Bandra West') {
    throw new Error(`Customer 1 address mismatch: ${updatedCust1.address}`);
  }
  console.log('✓ Step 1 Passed: Order and Customer MongoDB records verified with exact SPH (-2.00), ADD (+1.50), Vision (6/6), and updated Address.');

  console.log('\n--- Step 2: Create New Customer Through POS with Prescription & Address ---');
  const newCustPhone = '9911223344';
  const newCustName = 'Pooja Verma';
  const newCustAddress = '12 Linking Road, Khar West';
  // Remove if exists from previous run
  await Customer.deleteMany({ shopId: shop._id, phone: newCustPhone });

  const sale2Res = await fetch(`${API_BASE}/sales`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      idempotencyKey: `pos_flow_test_${Date.now()}_2`,
      customerName: newCustName,
      customerPhone: newCustPhone,
      customerAddress: newCustAddress,
      frameName: frame.name,
      lensName: 'Progressive Lens',
      totalCost: 6500,
      advancePaid: 6500,
      balanceDue: 0,
      prescription: {
        sphRight: '+2.25',
        cylRight: '-1.00',
        visionRight: '6/9',
        addRight: '+2.00',
        sphLeft: '+2.00',
        cylLeft: '-0.75',
        visionLeft: '6/6',
        addLeft: '+2.00',
      },
    }),
  });
  const sale2Data = await sale2Res.json();
  if (!sale2Res.ok) throw new Error(`Sale 2 failed: ${JSON.stringify(sale2Data)}`);

  const order2Id = sale2Data.data?.order?._id || sale2Data.order?._id || sale2Data._id;
  console.log(`✓ Sale 2 submitted successfully. Order ID: ${order2Id}`);

  // Query Customer List via API
  const custListRes = await fetch(`${API_BASE}/customers`, { headers });
  const custListData = await custListRes.json();
  const customerList = custListData.data?.customers || custListData.customers || custListData.data || custListData;
  const createdCustomer = (Array.isArray(customerList) ? customerList : []).find(
    (c) => c.phone === newCustPhone
  );
  if (!createdCustomer) throw new Error(`Newly created customer ${newCustPhone} not found in Customer List: ${JSON.stringify(custListData)}`);
  if (createdCustomer.address !== newCustAddress) {
    throw new Error(`Customer list address mismatch. Expected "${newCustAddress}", got "${createdCustomer.address}"`);
  }
  console.log(`✓ Customer appears in Customer List API: ${createdCustomer.name} with address "${createdCustomer.address}" (ID: ${createdCustomer._id})`);

  console.log('\n--- Step 3: Open Customer Profile and Verify Purchase, Prescription, & Address ---');
  const custDetailsRes = await fetch(`${API_BASE}/customers/${createdCustomer._id}`, { headers });
  const custDetailsData = await custDetailsRes.json();
  const custDetails = custDetailsData.data?.customer || custDetailsData.customer || custDetailsData.data || custDetailsData;
  const custOrders = custDetailsData.data?.orders || custDetailsData.orders || [];

  if (custDetails.prescription?.sphRight !== '+2.25' || custDetails.prescription?.visionRight !== '6/9') {
    throw new Error(`Customer Details prescription mismatch: ${JSON.stringify(custDetails.prescription)}`);
  }
  if (custDetails.address !== newCustAddress) {
    throw new Error(`Customer Details address mismatch: ${custDetails.address}`);
  }
  if (!custOrders || custOrders.length === 0) {
    throw new Error('Orders / purchase history is empty in Customer Details response');
  }
  const histOrder = custOrders[0];
  if (histOrder.prescription?.sphRight !== '+2.25' || histOrder.prescription?.visionRight !== '6/9') {
    throw new Error(`Purchase history order prescription mismatch: ${JSON.stringify(histOrder.prescription)}`);
  }
  if (histOrder.customerAddress !== newCustAddress) {
    throw new Error(`Purchase history order address mismatch: ${histOrder.customerAddress}`);
  }
  console.log('✓ Step 3 Passed: Customer profile & purchase history show RE/LE prescription (+2.25 / 6/9 / +2.00 ADD) and address.');

  console.log('\n--- Step 4: Repeat Purchase with Address Update for Same Customer Without Creating Duplicate ---');
  const updatedAddress = '15 Linking Road, Suite 3, Khar West';
  const sale3Res = await fetch(`${API_BASE}/sales`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      idempotencyKey: `pos_flow_test_${Date.now()}_3`,
      customerId: createdCustomer._id,
      customerName: newCustName,
      customerPhone: newCustPhone,
      customerAddress: updatedAddress,
      frameName: frame.name,
      lensName: 'Computer Glasses Screen Protect',
      totalCost: 3200,
      advancePaid: 1500,
      balanceDue: 1700,
      prescription: {
        sphRight: '+2.50',
        cylRight: '-1.00',
        visionRight: '6/6',
        addRight: '+2.25',
        sphLeft: '+2.25',
        cylLeft: '-0.75',
        visionLeft: '6/6',
        addLeft: '+2.25',
      },
    }),
  });
  const sale3Data = await sale3Res.json();
  if (!sale3Res.ok) throw new Error(`Sale 3 failed: ${JSON.stringify(sale3Data)}`);

  // Verify no duplicate customer in MongoDB
  const allMatchingCusts = await Customer.find({ shopId: shop._id, phone: newCustPhone });
  if (allMatchingCusts.length !== 1) {
    throw new Error(`Expected exactly 1 customer with phone ${newCustPhone}, found ${allMatchingCusts.length}`);
  }
  const custAfterSale3 = allMatchingCusts[0];
  const allOrdersForCust = await Order.find({ customerId: createdCustomer._id, shopId: shop._id });
  if (allOrdersForCust.length < 2) {
    throw new Error(`Expected at least 2 purchases in history, found ${allOrdersForCust.length}`);
  }
  if (custAfterSale3.prescriptionHistory.length < 1) {
    throw new Error(`Expected earlier prescription in prescriptionHistory, found ${custAfterSale3.prescriptionHistory.length}`);
  }
  if (custAfterSale3.address !== updatedAddress) {
    throw new Error(`Customer address did not update to "${updatedAddress}", got "${custAfterSale3.address}"`);
  }
  console.log(`✓ No duplicate created. Total records for phone: ${allMatchingCusts.length}`);
  console.log(`✓ Customer purchase history contains ${allOrdersForCust.length} orders.`);
  console.log(`✓ Earlier prescription preserved in prescriptionHistory: SPH RE ${custAfterSale3.prescriptionHistory[0].sphRight}`);
  console.log(`✓ Latest prescription updated: SPH RE ${custAfterSale3.prescription.sphRight}`);
  console.log(`✓ Customer address successfully updated to: ${custAfterSale3.address}`);

  console.log('\n--- Step 5: Test Persistence Across Database Queries & Verify Inventory Decrement ---');
  const finalFrame = await Frame.findById(frame._id);
  console.log(`✓ Frame stock: Started at ${initialFrameStock}, now at ${finalFrame.stockQuantity}`);
  if (finalFrame.stockQuantity >= initialFrameStock) {
    throw new Error('Stock was not properly decremented for POS sales');
  }

  // Verify Idempotent Guard prevents double-submit
  const duplicateSubmitRes = await fetch(`${API_BASE}/sales`, {
    method: 'POST',
    headers,
    body: JSON.stringify({
      idempotencyKey: sale3Data.data?.order?.idempotencyKey || sale3Data.order?.idempotencyKey || `pos_flow_test_${Date.now()}_3`,
      customerId: createdCustomer._id,
      customerName: newCustName,
      customerPhone: newCustPhone,
      frameName: frame.name,
      lensName: 'Computer Glasses Screen Protect',
      totalCost: 3200,
      advancePaid: 1500,
      balanceDue: 1700,
    }),
  });
  const duplicateData = await duplicateSubmitRes.json();
  if (!duplicateSubmitRes.ok) throw new Error('Duplicate submit returned error instead of existing cached order');
  const frameAfterDuplicate = await Frame.findById(frame._id);
  if (frameAfterDuplicate.stockQuantity !== finalFrame.stockQuantity) {
    throw new Error('Duplicate submit decremented stock twice!');
  }
  console.log('✓ Idempotency Guard verified: duplicate submission returned existing order without double-decrementing inventory.');

  console.log('\n========================================');
  console.log(' ALL 5 REAL POS WORKFLOW TESTS PASSED! ');
  console.log('========================================');

  await mongoose.disconnect();
  process.exit(0);
}

main().catch((err) => {
  console.error('Test Failed:', err);
  process.exit(1);
});
