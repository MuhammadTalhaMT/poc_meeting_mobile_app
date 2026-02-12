import 'package:burj/domain/entities/scoring_rubric.dart';

/// Built-in rubric presets for common conversation types.
class RubricPresets {
  RubricPresets._();

  static const customerService = ScoringRubric(
    id: 'customer_service',
    name: 'Customer Service',
    description: 'Evaluate customer service call quality',
    isBuiltIn: true,
    criteria: [
      ScoringCriterion(
        name: 'Greeting & Professionalism',
        description: 'Agent greeted customer warmly and maintained professional tone',
        weight: 0.15,
      ),
      ScoringCriterion(
        name: 'Active Listening',
        description: 'Agent listened to customer needs and confirmed understanding',
        weight: 0.20,
      ),
      ScoringCriterion(
        name: 'Problem Resolution',
        description: 'Agent effectively addressed and resolved the customer issue',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Product Knowledge',
        description: 'Agent demonstrated accurate knowledge of products and services',
        weight: 0.15,
      ),
      ScoringCriterion(
        name: 'Empathy & Rapport',
        description: 'Agent showed empathy and built rapport with the customer',
        weight: 0.15,
      ),
      ScoringCriterion(
        name: 'Closing & Follow-up',
        description: 'Agent closed the conversation properly with clear next steps',
        weight: 0.10,
      ),
    ],
  );

  static const sales = ScoringRubric(
    id: 'sales',
    name: 'Sales',
    description: 'Evaluate sales conversation effectiveness',
    isBuiltIn: true,
    criteria: [
      ScoringCriterion(
        name: 'Needs Discovery',
        description: 'Salesperson identified customer needs and pain points',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Value Proposition',
        description: 'Clearly communicated product value aligned to customer needs',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Objection Handling',
        description: 'Effectively addressed customer concerns and objections',
        weight: 0.20,
      ),
      ScoringCriterion(
        name: 'Rapport Building',
        description: 'Built trust and personal connection with the prospect',
        weight: 0.15,
      ),
      ScoringCriterion(
        name: 'Closing Technique',
        description: 'Used appropriate closing strategy and secured commitment',
        weight: 0.15,
      ),
    ],
  );

  static const retail = ScoringRubric(
    id: 'retail',
    name: 'Retail',
    description: 'Evaluate retail customer interaction quality',
    isBuiltIn: true,
    criteria: [
      ScoringCriterion(
        name: 'Welcome & Approach',
        description: 'Staff welcomed customer and initiated conversation naturally',
        weight: 0.20,
      ),
      ScoringCriterion(
        name: 'Product Recommendation',
        description: 'Provided relevant product suggestions based on customer needs',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Upselling & Cross-selling',
        description: 'Offered complementary or premium products appropriately',
        weight: 0.15,
      ),
      ScoringCriterion(
        name: 'Customer Experience',
        description: 'Ensured a positive and enjoyable shopping experience',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Checkout & Farewell',
        description: 'Handled checkout smoothly and ended interaction warmly',
        weight: 0.15,
      ),
    ],
  );

  static const general = ScoringRubric(
    id: 'general',
    name: 'General',
    description: 'General conversation quality assessment',
    isBuiltIn: true,
    criteria: [
      ScoringCriterion(
        name: 'Communication Clarity',
        description: 'Ideas were expressed clearly and concisely',
        weight: 0.30,
      ),
      ScoringCriterion(
        name: 'Topic Coverage',
        description: 'All relevant topics were addressed adequately',
        weight: 0.25,
      ),
      ScoringCriterion(
        name: 'Engagement',
        description: 'Participants were actively engaged in the conversation',
        weight: 0.20,
      ),
      ScoringCriterion(
        name: 'Outcome & Next Steps',
        description: 'Conversation reached a clear conclusion with defined next steps',
        weight: 0.25,
      ),
    ],
  );

  static List<ScoringRubric> get all => [
        customerService,
        sales,
        retail,
        general,
      ];

  static ScoringRubric? getById(String id) {
    for (final rubric in all) {
      if (rubric.id == id) return rubric;
    }
    return null;
  }
}
