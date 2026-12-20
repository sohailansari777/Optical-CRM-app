import { asyncHandler } from '../../utils/async-handler.js';
import { sendSuccess } from '../../utils/response.js';
import { aiService } from './ai.service.js';

export class AiController {
  getConfig = asyncHandler(async (req, res) => {
    const config = await aiService.getConfig(req.shopId);
    return sendSuccess(res, 200, config, 'AI assistant configuration retrieved');
  });

  updateConfig = asyncHandler(async (req, res) => {
    const config = await aiService.updateConfig(req.shopId, req.body);
    return sendSuccess(res, 200, config, 'AI assistant settings saved');
  });

  clearConfig = asyncHandler(async (req, res) => {
    const config = await aiService.clearConfig(req.shopId);
    return sendSuccess(res, 200, config, 'Custom shop Gemini API key removed');
  });

  chat = asyncHandler(async (req, res) => {
    const result = await aiService.chat({
      shopId: req.shopId,
      role: req.user?.role || 'staff',
      message: req.body.message,
      history: req.body.history,
    });
    return sendSuccess(res, 200, result, 'AI response generated');
  });
}

export const aiController = new AiController();
export default aiController;
