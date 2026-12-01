/**
 * Revenue Cloud Advanced pricing prehook (RevSignaling.SignalingApexProcessor).
 *
 * Blocks the transaction with an error when products TW-022 and TW-006
 * are both on the same sales transaction (quote / order).
 *
 * Register it as an Apex section placed ABOVE the Pricing Procedure section of
 * the procedure plan definition (Setup > Procedure Plan Definitions).
 * No DML here: DML is not supported inside procedure plan Apex hooks.
 */
global class ProductExclusionPreHook implements RevSignaling.SignalingApexProcessor {

    // Pairs of product codes that cannot be sold together.
    @TestVisible
    private static final List<List<String>> EXCLUSIVE_PAIRS = new List<List<String>>{
        new List<String>{ 'TW-022', 'TW-006' }
    };

    // Context tags on SalesTransactionItem that may hold the product Id / code.
    private static final List<String> PRODUCT_ID_TAGS   = new List<String>{ 'Product', 'ProductId' };
    private static final List<String> PRODUCT_CODE_TAGS = new List<String>{ 'ProductCode', 'ItemProductCode' };

    // Context tags that flag a line item as deleted.
    private static final List<String> DELETED_TAGS = new List<String>{ 'ItemUncheckedOnConfig', 'Deleted' };

    // Lets the unit test supply line items without a live pricing context.
    @TestVisible
    private static List<Object> mockItems;

    public RevSignaling.TransactionResponse execute(RevSignaling.TransactionRequest request) {
        RevSignaling.TransactionResponse response = new RevSignaling.TransactionResponse();
        try {
            List<Object> items = loadItems(request == null ? null : request.ctxInstanceId);
            Set<String> codes = getProductCodes(items);
            String error = findConflict(codes);
            if (error != null && hasUnpricedItem(items)) {
                response.status = RevSignaling.TransactionStatus.FAILED;
                response.message = error;
                return response;
            }
            response.status = RevSignaling.TransactionStatus.SUCCESS;
            response.message = 'Product exclusion check passed.';
        } catch (Exception e) {
            response.status = RevSignaling.TransactionStatus.FAILED;
            response.message = 'Product exclusion prehook failed: ' + e.getMessage();
        }
        return response;
    }

    /** Returns an error message if any exclusive pair is fully present, else null. */
    @TestVisible
    private static String findConflict(Set<String> codes) {
        for (List<String> pair : EXCLUSIVE_PAIRS) {
            if (codes.containsAll(pair)) {
                return 'Products ' + pair[0] + ' and ' + pair[1]
                    + ' cannot be added together. Remove one of them and try again.';
            }
        }
        return null;
    }

    private static List<Object> loadItems(String contextId) {
        if (Test.isRunningTest() && mockItems != null) {
            return mockItems;
        }
        Context.IndustriesContext ctx = new Context.IndustriesContext();
        Map<String, Object> output = ctx.queryTags(new Map<String, Object>{
            'contextId' => contextId,
            'tags' => new List<String>{ 'SalesTransactionItem' }
        });
        Map<String, Object> result = (Map<String, Object>) output.get('queryResult');
        List<Object> items = result == null ? null : (List<Object>) result.get('SalesTransactionItem');
        return items == null ? new List<Object>() : items;
    }

    /** Collects product codes from the line items, resolving product Ids through Product2. */
    @TestVisible
    private static Set<String> getProductCodes(List<Object> items) {
        Set<String> codes = new Set<String>();
        Set<Id> productIds = new Set<Id>();

        for (Object itemObj : items) {
            Map<String, Object> tagMap = (Map<String, Object>) ((Map<String, Object>) itemObj).get('tagValue');
            if (tagMap == null) continue;
            // Lines being deleted / unchecked must not count, otherwise the user
            // could never remove the conflicting line to fix the error.
            if (isDeleted(tagMap)) continue;

            for (String tag : PRODUCT_CODE_TAGS) {
                String v = tagString(tagMap, tag);
                if (String.isNotBlank(v)) codes.add(v.trim().toUpperCase());
            }
            for (String tag : PRODUCT_ID_TAGS) {
                String v = tagString(tagMap, tag);
                if (v != null && v.startsWith('01t') && (v.length() == 15 || v.length() == 18)) {
                    productIds.add((Id) v);
                }
            }
        }

        if (!productIds.isEmpty()) {
            for (Product2 p : [SELECT ProductCode FROM Product2 WHERE Id IN :productIds AND ProductCode != null]) {
                codes.add(p.ProductCode.trim().toUpperCase());
            }
        }
        return codes;
    }

    /**
     * True when at least one line has not been priced yet (a newly added / changed line).
     * On a pure delete the hook is handed the quote as it was BEFORE the delete: every line is
     * already priced and nothing marks the line being removed. Blocking that state would make the
     * conflict impossible to fix, so we only enforce the rule when something new is being saved.
     */
    @TestVisible
    private static Boolean hasUnpricedItem(List<Object> items) {
        for (Object itemObj : items) {
            Map<String, Object> tagMap = (Map<String, Object>) ((Map<String, Object>) itemObj).get('tagValue');
            if (tagMap == null || isDeleted(tagMap)) continue;
            if (tagString(tagMap, 'price_water_fall') == null && tagString(tagMap, 'NetUnitPrice') == null
                && tagString(tagMap, 'ItemTotalPrice') == null) {
                return true;
            }
        }
        return false;
    }
    /** True when the line item is flagged as deleted (SalesTransactionItem.Deleted / ItemUncheckedOnConfig). */
    private static Boolean isDeleted(Map<String, Object> tagMap) {
        for (String tag : DELETED_TAGS) {
            String v = tagString(tagMap, tag);
            if (v != null && (v.equalsIgnoreCase('true') || v == '1')) return true;
        }
        return false;
    }

    private static String tagString(Map<String, Object> tagMap, String tag) {
        Object node = tagMap.get(tag);
        if (node instanceof Map<String, Object>) {
            Object v = ((Map<String, Object>) node).get('tagValue');
            return v == null ? null : String.valueOf(v);
        }
        return node == null ? null : String.valueOf(node);
    }
}