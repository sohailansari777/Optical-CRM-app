import { Router } from 'express';
import { lensController } from './lens.controller.js';
import { authenticate } from '../../middlewares/authenticate.js';

const router = Router();

router.use(authenticate);

// Lens Sections (Spreadsheet / Table)
router.get('/sections', lensController.listSections);
router.post('/sections', lensController.createSection);
router.get('/sections/:id', lensController.getSectionById);
router.patch('/sections/:id', lensController.updateSection);
router.delete('/sections/:id', lensController.deleteSection);

// Direct Lens Stock CRUD
router.get('/stock', lensController.listLensStock);
router.post('/stock', lensController.createLensStock);
router.get('/stock/:id', lensController.getLensStockById);
router.patch('/stock/:id', lensController.updateLensStock);
router.patch('/stock/:id/stock', lensController.adjustLensStock);
router.delete('/stock/:id', lensController.deleteLensStock);

export default router;
